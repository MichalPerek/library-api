require "rails_helper"

RSpec.describe "GET /api/v1/books/:serial_number", type: :request do
  # High numbers cannot collide with the factory sequences.
  let(:book) { create(:book, serial_number: "900001", title: "Dune", author: "Frank Herbert") }

  def show
    get "/api/v1/books/#{book.serial_number}"
  end

  it "shows who has the book and the full borrowing history" do
    ada = create(:reader, card_number: "900002", name: "Ada Lovelace", email: "ada@example.com")
    alan = create(:reader, card_number: "900003", name: "Alan Turing", email: "alan@example.com")
    create(:borrowing) # another book's loan

    # Starts in winter time, ends in summer time, and is returned late.
    first = travel_to("2026-03-20 12:00") { BorrowingsService::Create.call(book: book, reader: ada) }
    travel_to("2026-04-25 16:30") { BorrowingsService::Return.call(book: book, borrowing_id: first.id) }
    second = travel_to("2026-05-04 09:15") { BorrowingsService::Create.call(book: book, reader: alan) }
    travel_to("2026-05-10 10:00") { show }

    current = {
      "id" => second.id,
      "borrowed_at" => "2026-05-04T09:15:00+02:00",
      "due_on" => "2026-06-03",
      "returned_at" => nil,
      "overdue" => false,
      "reader" => { "card_number" => "900003", "name" => "Alan Turing", "email" => "alan@example.com" }
    }
    past = {
      "id" => first.id,
      "borrowed_at" => "2026-03-20T12:00:00+01:00",
      "due_on" => "2026-04-19",
      "returned_at" => "2026-04-25T16:30:00+02:00",
      "overdue" => false,
      "reader" => include("card_number" => "900002")
    }
    expect(response).to have_http_status(:ok)
    expect(json).to match(
      "serial_number" => "900001",
      "title" => "Dune",
      "author" => "Frank Herbert",
      "status" => "borrowed",
      "current_borrowing" => current,
      "borrowings" => [ current, past ],
      "pagination" => { "page" => 1, "per_page" => 100, "total" => 2, "total_pages" => 1 }
    )
  end

  it "shows a returned book as available, with the latest borrowing first" do
    # Saved out of order, so ordering by id would fail.
    [ "2026-04-10", "2026-05-04", "2026-03-20" ].each do |day|
      create(:borrowing, :returned, book: book, borrowed_at: Time.zone.parse(day))
    end

    show

    expect(json).to include("status" => "available", "current_borrowing" => nil)
    expect(json["borrowings"].pluck("borrowed_at")).to eq([
      "2026-05-04T00:00:00+02:00", "2026-04-10T00:00:00+02:00", "2026-03-20T00:00:00+01:00"
    ])
  end

  it "pages through the history and still shows the current borrowing when it is not on the page" do
    # Newest first: the open loan is on page 1, so page 2 holds only returned ones.
    3.times { |i| create(:borrowing, :returned, book: book, borrowed_at: Time.zone.parse("2026-01-0#{i + 1}")) }
    current = create(:borrowing, book: book, borrowed_at: Time.zone.parse("2026-02-01"))

    get "/api/v1/books/#{book.serial_number}", params: { page: 2, per_page: 2 }

    expect(json).to include("status" => "borrowed", "current_borrowing" => include("id" => current.id))
    expect(json["borrowings"].pluck("borrowed_at")).to eq([ "2026-01-02T00:00:00+01:00", "2026-01-01T00:00:00+01:00" ])
    expect(json["pagination"]).to eq("page" => 2, "per_page" => 2, "total" => 4, "total_pages" => 2)
  end
end

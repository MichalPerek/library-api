require "rails_helper"

RSpec.describe "A borrowing's reminders", type: :request do
  let(:book) { create(:book) }
  let(:reader) { create(:reader) }

  def borrow(for_reader = reader)
    post "/api/v1/books/#{book.serial_number}/borrowings", params: { card_number: for_reader.card_number }, as: :json
    json.fetch("id")
  end

  def give_back(borrowing_id)
    patch "/api/v1/books/#{book.serial_number}/borrowings/#{borrowing_id}", params: { status: "returned" }, as: :json
  end

  def reminders_of(borrowing_id, serial_number: book.serial_number)
    get "/api/v1/books/#{serial_number}/borrowings/#{borrowing_id}/reminders"
  end

  it "lists both reminders of a new borrowing, soonest first" do
    reminders_of(borrow)

    expect(response).to have_http_status(:ok)
    expect(json["reminders"]).to match([
      { "kind" => "due_soon", "status" => "pending", "scheduled_at" => be_present, "sent_at" => nil, "attempts" => 0, "last_error" => nil },
      { "kind" => "due_today", "status" => "pending", "scheduled_at" => be_present, "sent_at" => nil, "attempts" => 0, "last_error" => nil }
    ])
  end

  it "shows the reminders cancelled once the book is returned, but a sent one as it was" do
    loan = borrow
    sent_at = Time.zone.local(2026, 12, 1, 3)
    book.borrowings.sole.reminders.find_by!(kind: "due_soon").update!(status: "sent", sent_at: sent_at, attempts: 2, last_error: "timeout")
    give_back(loan)

    reminders_of(loan)

    expect(json["reminders"]).to match([
      include("kind" => "due_soon", "status" => "sent", "sent_at" => sent_at.iso8601, "attempts" => 2, "last_error" => "timeout"),
      include("kind" => "due_today", "status" => "cancelled")
    ])
  end

  it "gives each borrowing of a book reminders of its own" do
    first = borrow
    give_back(first)
    second = borrow(create(:reader))

    reminders_of(first)
    expect(json["reminders"].map { |reminder| reminder["status"] }).to eq(%w[ cancelled cancelled ])

    reminders_of(second)
    expect(json["reminders"].map { |reminder| reminder["status"] }).to eq(%w[ pending pending ])
  end

  it "answers 404 for a book that is unknown or deleted, and for a borrowing that is not this book's" do
    loan = borrow
    other = create(:borrowing)
    create(:reminder, borrowing: other)

    [ "abc", "#{loan}abc", other.id ].each do |id|
      reminders_of(id)

      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("borrowing_not_found")
    end

    give_back(loan)
    BooksService::Delete.call(book: book)
    [ "999999", book.serial_number ].each do |serial_number|
      reminders_of(loan, serial_number: serial_number)

      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("book_not_found")
    end
  end
end

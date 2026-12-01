require "rails_helper"

RSpec.describe "Borrowing and returning", type: :request do
  let(:book) { create(:book) }
  let(:reader) { create(:reader, card_number: "000555") }

  def borrow(card_number = reader.card_number)
    post "/api/v1/books/#{book.serial_number}/borrowing", params: { card_number: card_number }, as: :json
  end

  def give_back(borrowing_id = book.borrowings.active.pick(:id))
    post "/api/v1/books/#{book.serial_number}/return", params: { borrowing_id: borrowing_id }, as: :json
  end

  it "borrows a book for 30 days" do
    # Just after local midnight (still 9 October in UTC), and the clocks go back during the loan.
    travel_to Time.zone.local(2026, 10, 10, 0, 30) do
      borrow
    end

    expect(response).to have_http_status(:created)
    expect(json["status"]).to eq("borrowed")
    expect(json["current_borrowing"]).to include("due_on" => "2026-11-09", "returned_at" => nil)
    expect(json.dig("current_borrowing", "reader", "card_number")).to eq("000555")
  end

  it "refuses to borrow a borrowed book" do
    borrow
    borrow(create(:reader).card_number)

    expect(response).to have_http_status(:conflict)
    expect(json.dig("error", "code")).to eq("book_already_borrowed")
  end

  it "refuses an unknown reader" do
    borrow("999999")

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "code")).to eq("reader_not_found")
  end

  it "requires a card number" do
    post "/api/v1/books/#{book.serial_number}/borrowing", as: :json

    expect(response).to have_http_status(:bad_request)
  end

  it "returns a book and makes it available again" do
    borrow
    give_back

    expect(response).to have_http_status(:ok)
    expect(json).to include("status" => "available", "current_borrowing" => nil)
    expect(book.borrowings.sole.returned_at).to be_present
  end

  it "refuses to return a book that is not borrowed" do
    give_back(create(:borrowing, :returned, book: book).id)

    expect(response).to have_http_status(:conflict)
    expect(json.dig("error", "code")).to eq("book_not_borrowed")
  end

  it "does not let a repeated return close the next reader's loan" do
    borrow
    first_loan = json.dig("current_borrowing", "id")
    give_back(first_loan)
    borrow(create(:reader).card_number)

    give_back(first_loan)

    expect(response).to have_http_status(:conflict)
    expect(json.dig("error", "code")).to eq("borrowing_not_current")
    expect(book.borrowings.active.count).to eq(1)
  end

  it "requires the borrowing id to return a book" do
    borrow

    post "/api/v1/books/#{book.serial_number}/return", as: :json

    expect(response).to have_http_status(:bad_request)
    expect(book.borrowings.active.count).to eq(1)
  end

  it "refuses to delete a borrowed book" do
    borrow

    delete "/api/v1/books/#{book.serial_number}"

    expect(response).to have_http_status(:conflict)
    expect(json.dig("error", "code")).to eq("book_borrowed")
    expect(book.reload).not_to be_deleted
  end

  it "answers 404 for a deleted book" do
    Books::Delete.call(book: book)
    borrow

    expect(response).to have_http_status(:not_found)
  end

  it "answers 503 when the book stays locked" do
    allow(Borrowings::Create).to receive(:call).and_raise(ActiveRecord::LockWaitTimeout)

    borrow

    expect(response).to have_http_status(:service_unavailable)
    expect(json.dig("error", "code")).to eq("busy")
  end

  it "answers 503 when the database cannot serialize the transaction" do
    allow(Borrowings::Create).to receive(:call).and_raise(ActiveRecord::SerializationFailure)

    borrow

    expect(response).to have_http_status(:service_unavailable)
    expect(json.dig("error", "code")).to eq("busy")
  end

  it "shows availability in the list" do
    borrow
    available = create(:book)
    create(:borrowing, :returned, book: available)

    get "/api/v1/books"

    statuses = json["books"].to_h { |item| item.values_at("serial_number", "status") }
    expect(statuses).to eq(book.serial_number => "borrowed", available.serial_number => "available")
  end

  it "shows the full borrowing history, newest first" do
    create(:borrowing, :returned, book: book, reader: reader, borrowed_at: 60.days.ago)
    borrow(create(:reader, card_number: "000777").card_number)

    get "/api/v1/books/#{book.serial_number}"

    expect(json["borrowings"].map { |item| item.dig("reader", "card_number") }).to eq(%w[ 000777 000555 ])
    expect(json["borrowings"].last["returned_at"]).to be_present
  end

  it "lists books without a query per book" do
    queries = lambda do
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get "/api/v1/books" }
      count
    end
    create(:borrowing)
    with_one_book = queries.call
    create_list(:borrowing, 3)

    expect(queries.call).to eq(with_one_book)
  end
end

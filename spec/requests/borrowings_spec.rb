require "rails_helper"

RSpec.describe "Borrowing and returning", type: :request do
  let(:book) { create(:book) }
  let(:reader) { create(:reader, card_number: "000555") }

  def borrow(card_number = reader.card_number, serial_number: book.serial_number)
    post "/api/v1/books/#{serial_number}/borrowings", params: { card_number: card_number }, as: :json
  end

  def give_back(borrowing_id = book.borrowings.active.pick(:id), serial_number: book.serial_number, status: "returned")
    patch "/api/v1/books/#{serial_number}/borrowings/#{borrowing_id}", params: { status: status }, as: :json
  end

  def expect_error(status, code)
    expect(response).to have_http_status(status)
    expect(json.dig("error", "code")).to eq(code)
  end

  describe "borrowing" do
    it "lends a book for 30 days" do
      # Just after local midnight (still 9 October in UTC), and the clocks go back during the loan.
      travel_to Time.zone.local(2026, 10, 10, 0, 30) do
        borrow
      end

      expect(response).to have_http_status(:created)
      expect(json).to include("id" => book.borrowings.sole.id, "due_on" => "2026-11-09", "returned_at" => nil)
      expect(json.dig("reader", "card_number")).to eq("000555")
    end

    it "refuses a borrowed book" do
      borrow
      borrow(create(:reader).card_number)

      expect_error(:conflict, "book_already_borrowed")
    end

    it "refuses an unknown reader" do
      borrow("999999")

      expect_error(:unprocessable_content, "reader_not_found")
    end

    it "answers 404 for a book that is unknown or deleted" do
      deleted = create(:book)
      BooksService::Delete.call(book: deleted)

      borrow(serial_number: "999999")
      expect_error(:not_found, "book_not_found")

      borrow(serial_number: deleted.serial_number)
      expect_error(:not_found, "book_not_found")
    end

    it "answers 503, to be retried, when the database is busy" do
      [ ActiveRecord::LockWaitTimeout, ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked ].each do |error|
        allow(BorrowingsService::Create).to receive(:call).and_raise(error)

        borrow

        expect_error(:service_unavailable, "busy")
      end
    end
  end

  describe "returning" do
    it "returns the borrowing and makes the book available again" do
      borrow
      give_back

      expect(response).to have_http_status(:ok)
      expect(json).to include("returned_at" => be_present, "reader" => include("card_number" => "000555"))
      expect(book.reload.borrowings.active).to be_empty
    end

    it "answers 200 to a repeated return and keeps the original return time" do
      borrow
      loan = book.borrowings.sole
      travel_to(1.day.from_now) { give_back(loan.id) }
      returned_at = loan.reload.returned_at
      updated_at = loan.updated_at

      travel_to(2.days.from_now) { give_back(loan.id) }

      expect(response).to have_http_status(:ok)
      expect(json["returned_at"]).to eq(returned_at.iso8601)
      expect(loan.reload).to have_attributes(returned_at: returned_at, updated_at: updated_at)
    end

    it "does not let a delayed return close the next reader's loan" do
      borrow
      first_loan = json["id"]
      give_back(first_loan)
      borrow(create(:reader).card_number)
      second_loan = book.borrowings.active.sole

      give_back(first_loan)

      expect(response).to have_http_status(:ok)
      expect(json["id"]).to eq(first_loan)
      expect(second_loan.reload.returned_at).to be_nil
      expect(second_loan.reminders.pluck(:status)).to all(eq("pending"))
    end

    it "answers 404 for a borrowing that is not this book's: another book's or malformed" do
      borrow
      other = create(:borrowing)

      [ other.id, "#{book.borrowings.sole.id}abc", "99999999999999999999" ].each do |id|
        give_back(id)

        expect_error(:not_found, "borrowing_not_found")
      end
      expect(book.borrowings.active.count).to eq(1)
      expect(other.reload.returned_at).to be_nil
    end


    it "accepts only the status returned" do
      borrow

      give_back(status: "borrowed")

      expect_error(:unprocessable_content, "validation_failed")
      expect(book.borrowings.active.count).to eq(1)
    end
  end
end

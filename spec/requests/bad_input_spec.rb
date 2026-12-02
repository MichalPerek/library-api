require "rails_helper"

RSpec.describe "Bad input", type: :request do
  let(:book_attributes) { { serial_number: "000042", title: "Dune", author: "Frank Herbert" } }
  let(:book) { create(:book) }

  def expect_error(status, code)
    expect(response).to have_http_status(status)
    expect(json.dig("error", "code")).to eq(code)
  end

  it "answers 400 to malformed JSON, and to a null byte the database would refuse" do
    post "/api/v1/books", params: "{oops", headers: { "CONTENT_TYPE" => "application/json" }
    expect_error(:bad_request, "bad_request")

    post "/api/v1/books", params: book_attributes.merge(title: "a\u0000b"), as: :json
    expect_error(:bad_request, "bad_request")

    get "/api/v1/books/%00"
    expect_error(:bad_request, "bad_request")
  end

  it "answers 400 to a field that is not a string, but still reports null as a missing value" do
    post "/api/v1/books", params: book_attributes.merge(title: 123), as: :json
    expect_error(:bad_request, "bad_request")

    post "/api/v1/readers", params: { card_number: "000007", name: true, email: "ada@example.com" }, as: :json
    expect_error(:bad_request, "bad_request")
    expect(Book.count + Reader.count).to eq(0)

    post "/api/v1/books", params: book_attributes.merge(title: nil), as: :json
    expect_error(:unprocessable_content, "validation_failed")
  end

  it "needs a card number to borrow and a status to return, both as text" do
    post "/api/v1/books/#{book.serial_number}/borrowings", as: :json
    expect_error(:bad_request, "bad_request")

    post "/api/v1/books/#{book.serial_number}/borrowings", params: { card_number: 200001 }, as: :json
    expect_error(:bad_request, "bad_request")

    borrowing = BorrowingsService::Create.call(book: book, reader: create(:reader))
    patch "/api/v1/books/#{book.serial_number}/borrowings/#{borrowing.id}", params: { status: true }, as: :json
    expect_error(:bad_request, "bad_request")
    expect(borrowing.reload.returned_at).to be_nil
  end
end

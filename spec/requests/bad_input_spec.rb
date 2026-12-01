require "rails_helper"

RSpec.describe "Bad input", type: :request do
  let(:book_attributes) { { serial_number: "000042", title: "Dune", author: "Frank Herbert" } }
  let(:book) { create(:book) }

  def expect_error(status, code)
    expect(response).to have_http_status(status)
    expect(json.dig("error", "code")).to eq(code)
  end

  it "rejects a null byte in a body, path or query" do
    post "/api/v1/books", params: book_attributes.merge(title: "a\u0000b"), as: :json
    expect_error(:bad_request, "bad_request")

    get "/api/v1/books/%00"
    expect_error(:bad_request, "bad_request")

    get "/api/v1/books?filter[]=%00"
    expect_error(:bad_request, "bad_request")
  end

  it "refuses a book field that is not a string" do
    [ true, 123, [ "x" ], { "x" => "y" } ].each do |value|
      post "/api/v1/books", params: book_attributes.merge(title: value), as: :json

      expect_error(:bad_request, "bad_request")
      expect(json.dig("error", "message")).to end_with("title")
    end
    expect(Book.count).to eq(0)
  end

  it "refuses a reader field that is not a string" do
    post "/api/v1/readers", params: { card_number: "000007", name: true, email: "ada@example.com" }, as: :json

    expect_error(:bad_request, "bad_request")
    expect(Reader.count).to eq(0)
  end

  it "still reports null as a missing value" do
    post "/api/v1/books", params: book_attributes.merge(title: nil), as: :json

    expect_error(:unprocessable_content, "validation_failed")
  end

  it "refuses a card number sent as a number" do
    reader = create(:reader, card_number: "200001")

    post "/api/v1/books/#{book.serial_number}/borrowing", params: { card_number: reader.card_number.to_i }, as: :json

    expect_error(:bad_request, "bad_request")
    expect(book.borrowings).to be_empty
  end

  it "takes a borrowing id only as a number or text" do
    borrowing = Borrowings::Create.call(book: book, reader: create(:reader))
    path = "/api/v1/books/#{book.serial_number}/return"

    [ true, borrowing.id + 0.5 ].each do |value|
      post path, params: { borrowing_id: value }, as: :json
      expect_error(:bad_request, "bad_request")
    end

    post path, params: { borrowing_id: borrowing.id.to_s }, as: :json
    expect(response).to have_http_status(:ok)
  end
end

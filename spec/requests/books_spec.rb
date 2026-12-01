require "rails_helper"

RSpec.describe "Books API", type: :request do
  describe "POST /api/v1/books" do
    let(:attributes) { { serial_number: "000042", title: "Dune", author: "Frank Herbert" } }

    it "adds a book" do
      post "/api/v1/books", params: attributes, as: :json

      expect(response).to have_http_status(:created)
      expect(json).to include("serial_number" => "000042", "title" => "Dune", "author" => "Frank Herbert")
      expect(Book.find_by(serial_number: "000042")).to have_attributes(title: "Dune", author: "Frank Herbert")
    end

    it "reports a duplicate the same way when another request saves it after validation" do
      create(:book, serial_number: "000042")
      book = Book.new(attributes)
      allow(Book).to receive(:new).and_return(book)
      # Skipping validation stands for having passed it before the other save.
      allow(book).to receive(:save!).and_wrap_original { |save| save.call(validate: false) }

      post "/api/v1/books", params: attributes, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
      expect(json.dig("error", "details")).to eq("serial_number" => [ "has already been taken" ])
    end

    # A query after the commit could time out and report a saved book as failed.
    it "does not look for a loan of the book it has just saved" do
      queries = []
      record = ->(*, payload) { queries << payload[:sql] }

      ActiveSupport::Notifications.subscribed(record, "sql.active_record") do
        post "/api/v1/books", params: attributes, as: :json
      end

      expect(response).to have_http_status(:created)
      expect(queries.grep(/borrowings/)).to be_empty
    end

    it "returns validation errors" do
      post "/api/v1/books", params: attributes.merge(serial_number: "42"), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
      expect(json.dig("error", "details")).to have_key("serial_number")
    end

    it "rejects a duplicate serial number" do
      create(:book, serial_number: "000042")

      post "/api/v1/books", params: attributes, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "answers 400 to an empty body" do
      post "/api/v1/books", params: {}, as: :json

      expect(response).to have_http_status(:bad_request)
      expect(json.dig("error", "code")).to eq("bad_request")
    end

    it "answers 400 to malformed JSON" do
      post "/api/v1/books", params: "{oops", headers: { "CONTENT_TYPE" => "application/json" }

      expect(response).to have_http_status(:bad_request)
      expect(json.dig("error", "code")).to eq("bad_request")
    end
  end

  describe "GET /api/v1/books" do
    it "lists books ordered by serial number without deleted ones" do
      create(:book, serial_number: "000002")
      create(:book, serial_number: "000001")
      create(:book, serial_number: "000003", deleted_at: Time.current)

      get "/api/v1/books"

      expect(json["books"].pluck("serial_number")).to eq(%w[ 000001 000002 ])
    end
  end

  describe "GET /api/v1/books/:serial_number" do
    it "returns the book" do
      book = create(:book)

      get "/api/v1/books/#{book.serial_number}"

      expect(json).to include("serial_number" => book.serial_number)
    end

    it "answers 404 for an unknown book" do
      get "/api/v1/books/999999"

      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("book_not_found")
    end
  end

  describe "DELETE /api/v1/books/:serial_number" do
    it "hides the book but keeps the row" do
      book = create(:book)

      delete "/api/v1/books/#{book.serial_number}"

      expect(response).to have_http_status(:no_content)
      expect(book.reload).to be_deleted

      get "/api/v1/books/#{book.serial_number}"
      expect(response).to have_http_status(:not_found)
    end
  end
end

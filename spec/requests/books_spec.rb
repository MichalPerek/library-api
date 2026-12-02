require "rails_helper"

RSpec.describe "Books API", type: :request do
  describe "POST /api/v1/books" do
    let(:attributes) { { serial_number: "000042", title: "Dune", author: "Frank Herbert" } }

    it "adds a book" do
      post "/api/v1/books", params: attributes, as: :json

      expect(response).to have_http_status(:created)
      expect(json).to include("serial_number" => "000042", "title" => "Dune", "author" => "Frank Herbert", "status" => "available")
      expect(Book.find_by(serial_number: "000042")).to have_attributes(title: "Dune", author: "Frank Herbert")
    end

    it "reports an invalid or taken serial number as a validation error" do
      post "/api/v1/books", params: attributes.merge(serial_number: "42"), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
      expect(json.dig("error", "details")).to have_key("serial_number")

      create(:book, serial_number: "000042")
      post "/api/v1/books", params: attributes, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to eq("serial_number" => [ "has already been taken" ])
    end
  end

  describe "GET /api/v1/books" do
    it "lists books by serial number with their availability, without deleted ones" do
      create(:borrowing, book: create(:book, serial_number: "000002"))
      create(:borrowing, :returned, book: create(:book, serial_number: "000001"))
      create(:book, serial_number: "000003", deleted_at: Time.current)

      get "/api/v1/books"

      expect(json["books"].map { |book| book.values_at("serial_number", "status") }).to eq([ %w[ 000001 available ], %w[ 000002 borrowed ] ])
      expect(json["pagination"]).to eq("page" => 1, "per_page" => 100, "total" => 2, "total_pages" => 1)
    end

    it "pages the list, and rejects a page that is not a positive whole number" do
      %w[ 000001 000002 000003 ].each { |serial| create(:book, serial_number: serial) }

      get "/api/v1/books", params: { page: 2, per_page: 2 }

      expect(json["books"].pluck("serial_number")).to eq(%w[ 000003 ])
      expect(json["pagination"]).to eq("page" => 2, "per_page" => 2, "total" => 3, "total_pages" => 2)

      [ { page: 0 }, { per_page: "abc" } ].each do |params|
        get "/api/v1/books", params: params

        expect(response).to have_http_status(:bad_request), "expected 400 for #{params}"
      end
    end

    it "does not query once per book" do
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

  describe "DELETE /api/v1/books/:serial_number" do
    it "hides the book but keeps the row" do
      book = create(:book)

      delete "/api/v1/books/#{book.serial_number}"

      expect(response).to have_http_status(:no_content)
      expect(book.reload).to be_deleted

      get "/api/v1/books/#{book.serial_number}"
      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("book_not_found")
    end

    it "refuses to delete a borrowed book" do
      book = create(:borrowing).book

      delete "/api/v1/books/#{book.serial_number}"

      expect(response).to have_http_status(:conflict)
      expect(json.dig("error", "code")).to eq("book_borrowed")
      expect(book.reload).not_to be_deleted
    end
  end
end

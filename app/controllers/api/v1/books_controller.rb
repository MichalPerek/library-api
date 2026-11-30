module Api
  module V1
    class BooksController < BaseController
      def index
        books = Book.kept.order(:serial_number)

        render json: { books: books.map { |book| BookSerializer.call(book) } }
      end

      def show
        render json: BookSerializer.call(find_book)
      end

      def create
        book = Book.create!(params.expect(book: [ :serial_number, :title, :author ]))

        render status: :created, json: BookSerializer.call(book)
      end

      def destroy
        find_book.update!(deleted_at: Time.current)

        head :no_content
      end

      private

      def find_book
        Book.kept.find_by(serial_number: params[:serial_number]) || raise(LibraryError::BookNotFound)
      end
    end
  end
end

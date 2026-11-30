module Api
  module V1
    class BooksController < BaseController
      def index
        books = Book.kept.includes(current_borrowing: :reader).order(:serial_number)

        render json: { books: books.map { |book| BookSerializer.call(book) } }
      end

      def show
        book = find_book(params[:serial_number])
        history = book.borrowings.includes(:reader).order(borrowed_at: :desc, id: :desc)

        render json: BookSerializer.call(book).merge(borrowings: history.map { |borrowing| BorrowingSerializer.call(borrowing) })
      end

      def create
        book = Book.create!(params.expect(book: [ :serial_number, :title, :author ]))

        render status: :created, json: BookSerializer.call(book)
      end

      def destroy
        find_book(params[:serial_number]).soft_delete!

        head :no_content
      end
    end
  end
end

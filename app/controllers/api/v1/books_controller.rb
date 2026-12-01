module Api
  module V1
    class BooksController < BaseController
      def index
        books = Book.kept.includes(current_borrowing: :reader).order(:serial_number)

        render json: { books: books.map { |book| BookSerializer.call(book) } }
      end

      def show
        book = find_book(params[:serial_number])
        history = book.borrowings.includes(:reader).order(borrowed_at: :desc, id: :desc).to_a
        # From the same query, so status and history cannot disagree.
        current = history.find { |borrowing| borrowing.returned_at.nil? }

        render json: BookSerializer.call(book, current_borrowing: current)
          .merge(borrowings: history.map { |borrowing| BorrowingSerializer.call(borrowing) })
      end

      def create
        book = Books::Create.call(attributes: expect_strings(:book, %i[ serial_number title author ]))

        render status: :created, json: BookSerializer.call(book, current_borrowing: nil)
      end

      def destroy
        Books::Delete.call(book: find_book(params[:serial_number]))

        head :no_content
      end
    end
  end
end

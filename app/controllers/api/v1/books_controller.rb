module Api
  module V1
    class BooksController < BaseController
      def index
        books, pagination = paginate(Book.kept.includes(current_borrowing: :reader).order(:serial_number))

        render json: { books: books.map { |book| BookSerializer.call(book) }, pagination: pagination }
      end

      def show
        # One snapshot, so status and history cannot disagree. The current
        # borrowing is read on its own: it may not be on the requested page.
        body = Book.transaction(isolation: :repeatable_read) do
          book = find_book(params[:serial_number])
          history, pagination = paginate(book.borrowings.includes(:reader).order(borrowed_at: :desc, id: :desc))

          BookSerializer.call(book, current_borrowing: book.current_borrowing)
            .merge(borrowings: history.map { |borrowing| BorrowingSerializer.call(borrowing) }, pagination: pagination)
        end

        render json: body
      end

      def create
        book = BooksService::Create.call(attributes: expect_strings(:book, %i[ serial_number title author ]))

        render status: :created, json: BookSerializer.call(book, current_borrowing: nil)
      end

      def destroy
        BooksService::Delete.call(book: find_book(params[:serial_number]))

        head :no_content
      end
    end
  end
end

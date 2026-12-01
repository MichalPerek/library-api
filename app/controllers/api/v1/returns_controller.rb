module Api
  module V1
    class ReturnsController < BaseController
      def create
        borrowing_id = params.expect(:borrowing_id)
        require_type(:borrowing_id, borrowing_id, Integer, String)
        book = find_book(params[:book_serial_number])

        Borrowings::Return.call(book: book, borrowing_id: borrowing_id)

        render json: BookSerializer.call(book, current_borrowing: nil)
      end
    end
  end
end

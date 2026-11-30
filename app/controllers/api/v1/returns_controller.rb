module Api
  module V1
    class ReturnsController < BaseController
      def create
        borrowing_id = params.expect(:borrowing_id)
        book = find_book(params[:book_serial_number])

        book.return_book!(borrowing_id)

        render json: BookSerializer.call(book, current_borrowing: nil)
      end
    end
  end
end

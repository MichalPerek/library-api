module Api
  module V1
    class ReturnsController < BaseController
      def create
        book = find_book(params[:book_serial_number])

        book.return_book!

        render json: BookSerializer.call(book.reload)
      end
    end
  end
end

module Api
  module V1
    class BorrowingsController < BaseController
      def create
        card_number = params.expect(:card_number)
        book = find_book(params[:book_serial_number])
        reader = Reader.find_by(card_number: card_number) or raise LibraryError::ReaderNotFound

        borrowing = book.borrow!(reader)

        render status: :created, json: BookSerializer.call(book, current_borrowing: borrowing)
      end
    end
  end
end

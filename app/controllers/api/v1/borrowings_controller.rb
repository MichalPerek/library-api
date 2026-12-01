module Api
  module V1
    class BorrowingsController < BaseController
      def create
        card_number = params.expect(:card_number)
        require_type(:card_number, card_number, String)
        book = find_book(params[:book_serial_number])
        reader = Reader.find_by(card_number: card_number) or raise LibraryError::ReaderNotFound

        borrowing = Borrowings::Create.call(book: book, reader: reader)

        render status: :created, json: BookSerializer.call(book, current_borrowing: borrowing)
      end
    end
  end
end

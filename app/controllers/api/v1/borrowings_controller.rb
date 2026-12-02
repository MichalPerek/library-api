module Api
  module V1
    class BorrowingsController < BaseController
      def create
        card_number = params.expect(:card_number)
        require_type(:card_number, card_number, String)
        book = find_book(params[:book_serial_number])
        reader = Reader.find_by(card_number: card_number) or raise LibraryError::ReaderNotFound

        borrowing = BorrowingsService::Create.call(book: book, reader: reader)

        render status: :created, json: BorrowingSerializer.call(borrowing)
      end

      # The only change a client can make to a borrowing is returning it.
      def update
        status = params.expect(:status)
        require_type(:status, status, String)
        unless status == "returned"
          return render_error(:unprocessable_content, "validation_failed", "Validation failed",
            { status: [ 'must be "returned"' ] })
        end

        book = find_book(params[:book_serial_number])

        borrowing = BorrowingsService::Return.call(book: book, borrowing_id: params[:id])

        render json: BorrowingSerializer.call(borrowing)
      end
    end
  end
end

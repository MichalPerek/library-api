module Api
  module V1
    class RemindersController < BaseController
      # A borrowing has two reminders, so there is no pagination.
      def index
        book = find_book(params[:book_serial_number])
        borrowing = book.borrowings.find_by(id: params[:id])
        # The id column casts "4abc" to 4, so compare the text too.
        raise LibraryError::BorrowingNotFound unless borrowing&.id.to_s == params[:id]

        reminders = borrowing.reminders.order(:scheduled_at, :id)

        render json: { reminders: reminders.map { |reminder| ReminderSerializer.call(reminder) } }
      end
    end
  end
end

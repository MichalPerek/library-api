module Borrowings
  class Return
    # The id stops a repeated return from closing the next reader's loan.
    def self.call(book:, borrowing_id:)
      book.with_lock do
        book.ensure_not_deleted!
        borrowing = book.borrowings.active.first or raise LibraryError::BookNotBorrowed
        raise LibraryError::BorrowingNotCurrent unless borrowing.id.to_s == borrowing_id.to_s

        borrowing.update!(returned_at: Time.current)
        borrowing
      end
    end
  end
end

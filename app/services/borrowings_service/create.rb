module BorrowingsService
  class Create
    def self.call(book:, reader:)
      book.with_lock do
        book.ensure_not_deleted!
        raise LibraryError::BookAlreadyBorrowed if book.borrowings.active.exists?

        # The lock leaves no trace, so a REPEATABLE READ delete with an older
        # snapshot would miss this loan. A new row version makes it fail instead.
        book.touch
        now = Time.current
        borrowing = book.borrowings.create!(reader: reader, borrowed_at: now, due_on: Borrowing.due_date_for(now))
        RemindersService::Schedule.call(borrowing: borrowing)
        borrowing
      end
    rescue ActiveRecord::RecordNotUnique
      # Backstop for a writer that skips the lock.
      raise LibraryError::BookAlreadyBorrowed
    end
  end
end

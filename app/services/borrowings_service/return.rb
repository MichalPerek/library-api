module BorrowingsService
  class Return
    # Safe to repeat: a borrowing that is already returned keeps its original
    # returned_at and is not written again. A book's other loans are never touched.
    def self.call(book:, borrowing_id:)
      book.with_lock do
        book.ensure_not_deleted!
        borrowing = book.borrowings.find_by(id: borrowing_id)
        # The id column casts "4abc" to 4, so compare the text too.
        raise LibraryError::BorrowingNotFound unless borrowing&.id.to_s == borrowing_id.to_s

        if borrowing.returned_at.nil?
          borrowing.update!(returned_at: Time.current)
          RemindersService::Cancel.call(borrowing: borrowing)
        end
        borrowing
      end
    end
  end
end

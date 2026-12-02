module BooksService
  class Delete
    def self.call(book:)
      book.with_lock do
        book.ensure_not_deleted!
        raise LibraryError::BookBorrowed if book.borrowings.active.exists?

        book.update!(deleted_at: Time.current)
      end
    end
  end
end

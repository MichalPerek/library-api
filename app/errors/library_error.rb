# Business rule violations. Each carries the HTTP status the API answers with;
# the error code in the response is derived from the class name.
class LibraryError < StandardError
  def status = :conflict
  def code = self.class.name.demodulize.underscore

  class BookNotFound < self
    def status = :not_found
    def message = "Book not found"
  end

  class ReaderNotFound < self
    def status = :unprocessable_content
    def message = "No reader with this card number"
  end

  class BookAlreadyBorrowed < self
    def message = "Book is already borrowed"
  end

  class BookNotBorrowed < self
    def message = "Book is not borrowed"
  end

  class BorrowingNotCurrent < self
    def message = "This is not the book's current borrowing"
  end

  class BookBorrowed < self
    def message = "A borrowed book cannot be deleted"
  end
end

class LibraryError < StandardError
  def code = self.class.name.demodulize.underscore

  class BookNotFound < self
    def message = "Book not found"
  end

  class BorrowingNotFound < self
    def message = "Borrowing not found"
  end

  class ReaderNotFound < self
    def message = "No reader with this card number"
  end

  class BookAlreadyBorrowed < self
    def message = "Book is already borrowed"
  end

  class BookBorrowed < self
    def message = "A borrowed book cannot be deleted"
  end
end

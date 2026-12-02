class BookSerializer
  # Writes pass in what they saved; a re-read could show another request's change.
  def self.call(book, current_borrowing: book.current_borrowing)
    {
      serial_number: book.serial_number,
      title: book.title,
      author: book.author,
      status: current_borrowing ? "borrowed" : "available",
      current_borrowing: current_borrowing && BorrowingSerializer.call(current_borrowing)
    }
  end
end

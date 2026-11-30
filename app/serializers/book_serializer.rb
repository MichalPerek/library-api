class BookSerializer
  # A write passes in the borrowing it just saved: reading it again after the
  # lock is released could show what another request did in the meantime.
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

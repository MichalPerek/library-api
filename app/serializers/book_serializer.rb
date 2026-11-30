class BookSerializer
  def self.call(book)
    borrowing = book.current_borrowing

    {
      serial_number: book.serial_number,
      title: book.title,
      author: book.author,
      status: borrowing ? "borrowed" : "available",
      current_borrowing: borrowing && BorrowingSerializer.call(borrowing)
    }
  end
end

class BookSerializer
  def self.call(book)
    {
      serial_number: book.serial_number,
      title: book.title,
      author: book.author
    }
  end
end

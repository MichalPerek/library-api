books = [
  [ "100001", "Solaris", "Stanisław Lem" ],
  [ "100002", "Dune", "Frank Herbert" ],
  [ "100003", "Emma", "Jane Austen" ],
  [ "100004", "The Trial", "Franz Kafka" ]
].map do |serial_number, title, author|
  Book.find_or_create_by!(serial_number: serial_number) do |book|
    book.title = title
    book.author = author
  end
end

readers = [
  [ "200001", "Ada Lovelace", "ada@example.com" ],
  [ "200002", "Alan Turing", "alan@example.com" ]
].map do |card_number, name, email|
  Reader.find_or_create_by!(card_number: card_number) do |reader|
    reader.name = name
    reader.email = email
  end
end

# [ book, reader, days until due ]. The fourth book stays available.
[
  [ books[0], readers[0], Reminder::DUE_SOON_DAYS ],
  [ books[1], readers[1], 0 ],
  [ books[2], readers[0], -5 ]
].each do |book, reader, days_left|
  next if book.deleted? || book.borrowings.exists?

  borrowed_on = Date.current + days_left - Borrowing::LOAN_PERIOD_DAYS
  borrowed_at = borrowed_on.in_time_zone.change(hour: 12)
  Borrowing.transaction do
    borrowing = book.borrowings.create!(
      reader: reader, borrowed_at: borrowed_at, due_on: Borrowing.due_date_for(borrowed_at)
    )
    RemindersService::Schedule.call(borrowing: borrowing)
  end
end

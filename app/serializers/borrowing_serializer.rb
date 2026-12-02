class BorrowingSerializer
  def self.call(borrowing)
    {
      id: borrowing.id,
      borrowed_at: borrowing.borrowed_at.iso8601,
      due_on: borrowing.due_on.iso8601,
      returned_at: borrowing.returned_at&.iso8601,
      overdue: borrowing.overdue?,
      reader: ReaderSerializer.call(borrowing.reader)
    }
  end
end

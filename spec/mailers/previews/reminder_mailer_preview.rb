# Browse at http://localhost:3000/rails/mailers
# Uses unsaved sample records, so it works with an empty database.
class ReminderMailerPreview < ActionMailer::Preview
  def due_soon
    ReminderMailer.with(borrowing: sample(due_on: Date.current + Borrowing::DUE_SOON_DAYS)).due_soon
  end

  def due_today
    ReminderMailer.with(borrowing: sample(due_on: Date.current)).due_today
  end

  private

  def sample(due_on:)
    Borrowing.new(
      book: Book.new(serial_number: "000001", title: "Solaris", author: "Stanisław Lem"),
      reader: Reader.new(card_number: "000001", name: "Ada Lovelace", email: "ada@example.com"),
      due_on: due_on
    )
  end
end

class ReminderMailer < ApplicationMailer
  before_action { @borrowing = params.fetch(:borrowing) }

  def due_soon
    remind "Reminder: \"#{@borrowing.book.title}\" is due on #{@borrowing.due_on.to_fs(:long)}"
  end

  def due_today
    remind "Reminder: \"#{@borrowing.book.title}\" is due today"
  end

  private

  def remind(subject)
    mail to: @borrowing.reader.email, subject: subject
  end
end

# Sends one reminder at most once under normal operation. If the process dies
# after sending but before the commit, the reminder is sent again: a duplicate
# is preferred over a silently lost one.
class SendReminderJob < ApplicationJob
  # Email has its own queue and worker, so a slow mail server delays nothing else.
  queue_as :mailers

  # Active Job does the retrying. When it gives up, the job goes straight to
  # Sidekiq's dead set instead of being retried again by Sidekiq.
  sidekiq_options retry: 0
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(borrowing_id, kind)
    Borrowing.transaction do
      # Checked again here, under a row lock: since the job was enqueued the book
      # may have been returned or another job may have sent this reminder.
      borrowing = Borrowing.awaiting_reminder(kind).lock.find_by(id: borrowing_id)
      next unless borrowing

      ReminderMailer.with(borrowing: borrowing).public_send(kind).deliver_now
      borrowing.update!(Borrowing::REMINDER_SENT_COLUMNS.fetch(kind) => Time.current)
    end
  end
end

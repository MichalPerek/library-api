# Sends one reminder at most once under normal operation. If the process dies
# after the mail server accepted it but before it is marked as sent, it is sent
# again: a duplicate is preferred over a silently lost one.
class SendReminderJob < ApplicationJob
  # Email has its own queue and worker, so a slow mail server delays nothing else.
  queue_as :mailers

  def perform(borrowing_id, kind)
    # Checks again that the reminder is still wanted: since the job was enqueued
    # the book may have been returned or another worker may have taken it.
    return unless Borrowing.claim_reminder(borrowing_id, kind)

    deliver(Borrowing.where(id: borrowing_id), kind)
  end

  private

  # No transaction or row lock is open while mail is sent, so a slow mail server
  # cannot block returning the book at the desk.
  def deliver(loan, kind)
    columns = Borrowing::REMINDER_COLUMNS.fetch(kind)
    delivered = false

    ReminderMailer.with(borrowing: loan.sole).public_send(kind).deliver_now
    delivered = true
    loan.update_all(columns[:sent] => Time.current)
  ensure
    # `ensure` rather than `rescue`: a worker shutting down interrupts the job
    # with an exception that is not a StandardError.
    loan.update_all(columns[:claimed] => nil) unless delivered
  end
end

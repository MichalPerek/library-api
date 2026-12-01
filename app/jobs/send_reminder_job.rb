# A crash between sending and marking as sent causes a duplicate, which is
# preferred over losing the reminder.
class SendReminderJob < ApplicationJob
  queue_as :mailers

  def perform(borrowing_id, kind)
    if (claimed_at = Borrowing.claim_reminder(borrowing_id, kind))
      deliver(Borrowing.where(id: borrowing_id), kind, claimed_at)
    elsif Borrowing.awaiting_reminder(kind).exists?(borrowing_id)
      # The claim's owner may be dead, so come back after it has expired. This uses
      # no error attempt and ends once the reminder is sent or no longer due.
      retry_job wait: Borrowing::REMINDER_CLAIM_TIMEOUT + 1.minute
    end
  end

  private

  # No transaction is open while sending, so slow mail cannot block a return.
  def deliver(loan, kind, claimed_at)
    columns = Borrowing::REMINDER_COLUMNS.fetch(kind)
    delivered = false

    ReminderMailer.with(borrowing: loan.sole).public_send(kind).deliver_now
    delivered = true
    loan.update_all(columns[:sent] => Time.current)
  ensure
    # `ensure`, because a worker shutdown raises a non-StandardError.
    # Only our own claim: another worker may have taken over an expired one.
    loan.where(columns[:claimed] => claimed_at).update_all(columns[:claimed] => nil) unless delivered
  end
end

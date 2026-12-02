module RemindersService
  # Sends one reminder, at most once at a time, and records what happened.
  #
  # Claiming is a single UPDATE, so of any number of workers only one gets it.
  # No transaction or lock is open while the email is sent. Every later write
  # names the claim it was made under, so a worker that lost its claim (it
  # outlived CLAIM_TIMEOUT) or whose reminder was cancelled meanwhile changes
  # nothing. Safe to call again at any time: it does nothing unless the reminder
  # is due, and nothing is retried except through the reminder's own state.
  class Deliver
    def self.call(reminder_id:)
      claimed_at = claim(reminder_id) or return
      reminder = Reminder.includes(borrowing: %i[ book reader ])
        .find_by(id: reminder_id, status: "processing", claimed_at: claimed_at) or return

      if reminder.attempts > Reminder::MAX_ATTEMPTS
        # Every attempt was a worker that stopped, so there is no error to show.
        give_up(reminder, "Workers stopped before finishing #{Reminder::MAX_ATTEMPTS} attempts")
      elsif reminder.borrowing.returned_at
        finish(reminder, status: "cancelled")
      elsif Time.current >= reminder.window_ends_at
        give_up(reminder, "Too late to send: the #{reminder.kind.humanize.downcase} window has passed")
      else
        send_email(reminder)
      end
    end

    # A fresh claim and a claim whose worker has gone quiet are claimed the same way.
    def self.claim(reminder_id)
      claimed_at = Time.current.floor(6)
      claimed = Reminder.due(claimed_at).where(id: reminder_id)
        .update_all([ "status = 'processing', claimed_at = ?, attempts = attempts + 1, updated_at = ?", claimed_at, claimed_at ]) == 1

      claimed_at if claimed
    end
    private_class_method :claim

    def self.send_email(reminder)
      begin
        ReminderMailer.with(borrowing: reminder.borrowing).public_send(reminder.kind).deliver_now
      rescue StandardError => error
        return record_failure(reminder, error)
      end

      # A crash or database error before this line means a duplicate email later.
      finish(reminder, status: "sent", sent_at: Time.current, last_error: nil)
    end
    private_class_method :send_email

    def self.record_failure(reminder, error)
      reason = "#{error.class}: #{error.message}".truncate(Reminder::LAST_ERROR_LIMIT)

      if reminder.attempts >= Reminder::MAX_ATTEMPTS
        give_up(reminder, reason)
      else
        retry_at = Time.current + Reminder.retry_delay(reminder.attempts)
        finish(reminder, status: "pending", scheduled_at: retry_at, last_error: reason)
      end
    end
    private_class_method :record_failure

    def self.give_up(reminder, reason)
      Rails.logger.error(
        "[reminders] gave up: reminder_id=#{reminder.id} borrowing_id=#{reminder.borrowing_id} " \
        "kind=#{reminder.kind} due_on=#{reminder.borrowing.due_on} reason=#{reason}"
      )
      finish(reminder, status: "failed", last_error: reason)
    end
    private_class_method :give_up

    # True only if this worker still owned the reminder.
    def self.finish(reminder, **changes)
      Reminder.where(id: reminder.id, status: "processing", claimed_at: reminder.claimed_at)
        .update_all(changes.merge(updated_at: Time.current)) == 1
    end
    private_class_method :finish
  end
end

class ReminderSerializer
  # Leaves out the worker's claim (`claimed_at`) and the row's bookkeeping.
  def self.call(reminder)
    {
      kind: reminder.kind,
      status: reminder.status,
      scheduled_at: reminder.scheduled_at.iso8601,
      sent_at: reminder.sent_at&.iso8601,
      attempts: reminder.attempts,
      last_error: reminder.last_error
    }
  end
end

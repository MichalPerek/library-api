# Finds reminders that are due and queues them. The database is the source of
# truth: a reminder whose job was lost or failed is simply found again by the
# next scan.
class SendDueRemindersJob < ApplicationJob
  BATCH_SIZE = 1_000

  queue_as :default

  def perform
    Reminder.due.in_batches(of: BATCH_SIZE) do |batch|
      ActiveJob.perform_all_later(batch.ids.map { |id| SendReminderJob.new(id) })
    end
  end
end

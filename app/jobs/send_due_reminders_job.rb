# Runs on a schedule (config/schedule.yml) and enqueues one job per reminder
# that is due. Running it again is harmless.
class SendDueRemindersJob < ApplicationJob
  queue_as :default

  def perform
    Borrowing::REMINDER_COLUMNS.each_key do |kind|
      Borrowing.awaiting_reminder(kind).in_batches(of: 1_000) do |batch|
        ActiveJob.perform_all_later(batch.ids.map { |id| SendReminderJob.new(id, kind) })
      end
    end
  end
end

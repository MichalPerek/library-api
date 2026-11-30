# Runs on a schedule (config/schedule.yml) and enqueues one job per reminder
# that is due. Running it again is harmless.
class SendDueRemindersJob < ApplicationJob
  queue_as :default

  def perform
    Borrowing::REMINDER_SENT_COLUMNS.each_key do |kind|
      Borrowing.awaiting_reminder(kind).find_each do |borrowing|
        SendReminderJob.perform_later(borrowing.id, kind)
      end
    end
  end
end

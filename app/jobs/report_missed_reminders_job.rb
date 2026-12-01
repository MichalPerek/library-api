class ReportMissedRemindersJob < ApplicationJob
  queue_as :default

  def perform
    Borrowing::REMINDER_COLUMNS.each_key do |kind|
      Borrowing.missed_reminder(kind).find_each do |loan|
        Rails.logger.error(
          "[reminders] not recorded as sent: borrowing_id=#{loan.id} kind=#{kind} due_on=#{loan.due_on}"
        )
      end
    end
  end
end

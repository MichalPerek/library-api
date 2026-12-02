module RemindersService
  class Schedule
    # Call inside the transaction that creates the borrowing, so a borrowing never exists without them.
    def self.call(borrowing:)
      Reminder::SCHEDULE.each_key do |kind|
        borrowing.reminders.create!(kind: kind, scheduled_at: Reminder.first_send_at(borrowing.due_on, kind))
      end
    end
  end
end

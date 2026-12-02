module RemindersService
  class Cancel
    # Sent and failed reminders stay as they are, as a record of what happened.
    # Call inside the transaction that returns the borrowing.
    def self.call(borrowing:)
      borrowing.reminders.outstanding.update_all(status: "cancelled", updated_at: Time.current)
    end
  end
end

class AddReminderClaimsToBorrowings < ActiveRecord::Migration[8.1]
  def change
    add_column :borrowings, :due_soon_reminder_claimed_at, :datetime
    add_column :borrowings, :due_date_reminder_claimed_at, :datetime
  end
end

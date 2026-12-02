class Borrowing < ApplicationRecord
  LOAN_PERIOD_DAYS = 30

  belongs_to :book
  belongs_to :reader
  has_many :reminders

  scope :active, -> { where(returned_at: nil) }

  # Stored, so changing the loan period does not move existing due dates.
  def self.due_date_for(borrowed_at)
    borrowed_at.in_time_zone.to_date + LOAN_PERIOD_DAYS
  end

  def overdue?
    returned_at.nil? && due_on < Date.current
  end
end

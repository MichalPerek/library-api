class Borrowing < ApplicationRecord
  LOAN_PERIOD_DAYS = 30

  belongs_to :book
  belongs_to :reader

  scope :active, -> { where(returned_at: nil) }

  # The due date is a calendar day in the library's time zone. It is stored, so
  # a later change of the loan period does not move existing due dates.
  def self.due_date_for(borrowed_at)
    borrowed_at.in_time_zone.to_date + LOAN_PERIOD_DAYS
  end

  def overdue?
    returned_at.nil? && due_on < Date.current
  end
end

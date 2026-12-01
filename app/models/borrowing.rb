class Borrowing < ApplicationRecord
  LOAN_PERIOD_DAYS = 30
  DUE_SOON_DAYS = 3

  REMINDER_COLUMNS = {
    "due_soon" => { claimed: :due_soon_reminder_claimed_at, sent: :due_soon_reminder_sent_at },
    "due_today" => { claimed: :due_date_reminder_claimed_at, sent: :due_date_reminder_sent_at }
  }.freeze

  # Must exceed mail server timeouts and be shorter than the scan interval.
  REMINDER_CLAIM_TIMEOUT = 10.minutes

  # The daily report looks this far back, so a skipped report is made up later.
  MISSED_REPORT_DAYS = 7

  belongs_to :book
  belongs_to :reader

  scope :active, -> { where(returned_at: nil) }

  # "Due soon" is a range, so a missed run is made up on a following day.
  scope :awaiting_reminder, ->(kind) {
    today = Date.current
    due_on = { "due_soon" => (today + 1)..(today + DUE_SOON_DAYS), "due_today" => today }.fetch(kind)

    active.where(due_on: due_on, REMINDER_COLUMNS.fetch(kind)[:sent] => nil)
  }

  # Unsent, and too late to send now.
  scope :missed_reminder, ->(kind) {
    last_due_on = Date.current - { "due_soon" => 0, "due_today" => 1 }.fetch(kind)
    due_on = (last_due_on - (MISSED_REPORT_DAYS - 1))..last_due_on

    active.where(due_on: due_on, REMINDER_COLUMNS.fetch(kind)[:sent] => nil)
  }

  # A single UPDATE: only one worker wins, and no lock is held afterwards.
  # Returns the claim time, which identifies the owner, or nil.
  def self.claim_reminder(id, kind)
    column = REMINDER_COLUMNS.fetch(kind)[:claimed]
    claimed_at = Time.current

    claimed = awaiting_reminder(kind)
      .where(id: id, column => [ nil, ..REMINDER_CLAIM_TIMEOUT.ago ])
      .update_all(column => claimed_at) == 1

    claimed_at if claimed
  end

  # Stored, so changing the loan period does not move existing due dates.
  def self.due_date_for(borrowed_at)
    borrowed_at.in_time_zone.to_date + LOAN_PERIOD_DAYS
  end

  def overdue?
    returned_at.nil? && due_on < Date.current
  end
end

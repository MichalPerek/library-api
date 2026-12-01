class Book < ApplicationRecord
  has_many :borrowings
  has_one :current_borrowing, -> { active }, class_name: "Borrowing"

  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  # A serial identifies one physical book: never reused, even after deletion.
  validates :serial_number, SixDigitNumber.validation
  validates :title, presence: true, length: { maximum: 500 }
  validates :author, presence: true, length: { maximum: 255 }

  # Every write locks the book row first, so writes to one book run in turn.
  def borrow!(reader)
    with_lock do
      ensure_not_deleted!
      raise LibraryError::BookAlreadyBorrowed if borrowings.active.exists?

      # The lock leaves no trace, so a REPEATABLE READ delete with an older
      # snapshot would miss this loan. A new row version makes it fail instead.
      touch
      now = Time.current
      borrowings.create!(reader: reader, borrowed_at: now, due_on: Borrowing.due_date_for(now))
    end
  rescue ActiveRecord::RecordNotUnique
    # Backstop for a writer that skips the lock.
    raise LibraryError::BookAlreadyBorrowed
  end

  # The id stops a repeated return from closing the next reader's loan.
  def return_book!(borrowing_id)
    with_lock do
      ensure_not_deleted!
      borrowing = borrowings.active.first or raise LibraryError::BookNotBorrowed
      raise LibraryError::BorrowingNotCurrent unless borrowing.id.to_s == borrowing_id.to_s

      borrowing.update!(returned_at: Time.current)
      borrowing
    end
  end

  def soft_delete!
    with_lock do
      ensure_not_deleted!
      raise LibraryError::BookBorrowed if borrowings.active.exists?

      update!(deleted_at: Time.current)
    end
  end

  def deleted?
    deleted_at.present?
  end

  private

  def ensure_not_deleted!
    raise LibraryError::BookNotFound if deleted?
  end
end

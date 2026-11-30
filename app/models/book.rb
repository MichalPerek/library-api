class Book < ApplicationRecord
  has_many :borrowings
  has_one :current_borrowing, -> { active }, class_name: "Borrowing"

  # Deleted books stay in the table so borrowing history survives. An explicit
  # scope is used instead of default_scope to avoid hidden query behaviour.
  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  # A serial number identifies one physical book, so it is never reused,
  # not even after the book is deleted.
  validates :serial_number, SixDigitNumber.validation
  validates :title, :author, presence: true

  # borrow!, return_book! and soft_delete! all lock the book row first, so for
  # one book they run one after another and each sees the others' result.

  def borrow!(reader)
    with_lock do
      ensure_not_deleted!
      raise LibraryError::BookAlreadyBorrowed if borrowings.active.exists?

      now = Time.current
      borrowings.create!(reader: reader, borrowed_at: now, due_on: Borrowing.due_date_for(now))
    end
  rescue ActiveRecord::RecordNotUnique
    # Backstop: the unique index rejects a second active borrowing even if it
    # was written without taking the lock.
    raise LibraryError::BookAlreadyBorrowed
  end

  # The caller names the borrowing being returned. A repeated or delayed request
  # therefore cannot close the loan of whoever borrowed the book afterwards.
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

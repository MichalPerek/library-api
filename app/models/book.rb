class Book < ApplicationRecord
  has_many :borrowings
  has_one :current_borrowing, -> { active }, class_name: "Borrowing"

  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  # A serial identifies one physical book: never reused, even after deletion.
  validates :serial_number,
    presence: true,
    uniqueness: true,
    format: { with: /\A[0-9]{6}\z/, message: "must be exactly six digits", allow_blank: true }
  validates :title, presence: true, length: { maximum: 500 }, format: SINGLE_LINE
  validates :author, presence: true, length: { maximum: 255 }, format: SINGLE_LINE

  def deleted?
    deleted_at.present?
  end

  # Every service that writes to a book locks its row first, so writes to one
  # book run in turn, then calls this on the reloaded record.
  def ensure_not_deleted!
    raise LibraryError::BookNotFound if deleted?
  end
end

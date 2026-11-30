class Book < ApplicationRecord
  # Deleted books stay in the table so borrowing history survives. An explicit
  # scope is used instead of default_scope to avoid hidden query behaviour.
  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  # A serial number identifies one physical book, so it is never reused,
  # not even after the book is deleted.
  validates :serial_number, SixDigitNumber.validation
  validates :title, :author, presence: true

  def deleted?
    deleted_at.present?
  end
end

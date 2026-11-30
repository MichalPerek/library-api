class Book < ApplicationRecord
  SIX_DIGITS = /\A[0-9]{6}\z/

  # Deleted books stay in the table so borrowing history survives. An explicit
  # scope is used instead of default_scope to avoid hidden query behaviour.
  scope :kept, -> { where(deleted_at: nil) }

  normalizes :title, :author, with: ->(value) { value.strip }

  # A serial number identifies one physical book, so it is never reused,
  # not even after the book is deleted.
  validates :serial_number,
    presence: true,
    format: { with: SIX_DIGITS, message: "must be exactly six digits", allow_blank: true },
    uniqueness: true
  validates :title, :author, presence: true

  def deleted?
    deleted_at.present?
  end
end

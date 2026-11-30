class Reader < ApplicationRecord
  has_many :borrowings

  normalizes :name, with: ->(value) { value.strip }
  normalizes :email, with: ->(value) { value.strip.downcase }

  validates :card_number, SixDigitNumber.validation
  validates :name, presence: true
  validates :email,
    presence: true,
    format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true },
    # Compares lower(email), which is what the unique index is built on.
    uniqueness: { case_sensitive: false }
end

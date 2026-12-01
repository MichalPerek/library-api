class Reader < ApplicationRecord
  has_many :borrowings

  normalizes :name, with: ->(value) { value.strip }
  normalizes :email, with: ->(value) { value.strip.downcase }

  validates :card_number, SixDigitNumber.validation
  validates :name, presence: true, length: { maximum: 255 }, format: SINGLE_LINE
  validates :email,
    presence: true,
    # The longest address SMTP can deliver to.
    length: { maximum: 254 },
    format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true },
    # Matches the unique index on lower(email).
    uniqueness: { case_sensitive: false }
  # The mail library rewrites or cannot parse these, so mail would go elsewhere or fail.
  validates :email, format: { without: /=\?|\A\.+@/ }
end

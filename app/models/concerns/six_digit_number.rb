module SixDigitNumber
  FORMAT = /\A[0-9]{6}\z/

  def self.validation
    { presence: true, uniqueness: true,
      format: { with: FORMAT, message: "must be exactly six digits", allow_blank: true } }
  end
end

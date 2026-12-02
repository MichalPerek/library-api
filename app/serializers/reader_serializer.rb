class ReaderSerializer
  def self.call(reader)
    {
      card_number: reader.card_number,
      name: reader.name,
      email: reader.email
    }
  end
end

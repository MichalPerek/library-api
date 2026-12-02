module ReadersService
  class Create
    def self.call(attributes:)
      reader = Reader.new(attributes)
      reader.save!
      reader
    rescue ActiveRecord::RecordNotUnique
      # Another request saved the same value after our validation passed.
      # Validating again sees it and reports it like any other duplicate.
      reader.validate!
      raise
    end
  end
end

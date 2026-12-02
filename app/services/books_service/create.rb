module BooksService
  class Create
    def self.call(attributes:)
      book = Book.new(attributes)
      book.save!
      book
    rescue ActiveRecord::RecordNotUnique
      # Another request saved the same value after our validation passed.
      # Validating again sees it and reports it like any other duplicate.
      book.validate!
      raise
    end
  end
end

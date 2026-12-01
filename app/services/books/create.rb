module Books
  class Create
    def self.call(attributes:)
      Book.create!(attributes)
    end
  end
end

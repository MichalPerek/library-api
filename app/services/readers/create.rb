module Readers
  class Create
    def self.call(attributes:)
      Reader.create!(attributes)
    end
  end
end

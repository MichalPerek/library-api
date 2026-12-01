module Api
  module V1
    class ReadersController < BaseController
      def index
        readers = Reader.order(:card_number)

        render json: { readers: readers.map { |reader| ReaderSerializer.call(reader) } }
      end

      def create
        reader = Readers::Create.call(attributes: expect_strings(:reader, %i[ card_number name email ]))

        render status: :created, json: ReaderSerializer.call(reader)
      end
    end
  end
end

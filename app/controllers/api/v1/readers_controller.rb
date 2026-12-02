module Api
  module V1
    class ReadersController < BaseController
      def index
        readers, pagination = paginate(Reader.order(:card_number))

        render json: { readers: readers.map { |reader| ReaderSerializer.call(reader) }, pagination: pagination }
      end

      def create
        reader = ReadersService::Create.call(attributes: expect_strings(:reader, %i[ card_number name email ]))

        render status: :created, json: ReaderSerializer.call(reader)
      end
    end
  end
end

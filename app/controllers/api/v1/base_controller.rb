module Api
  module V1
    class BaseController < ApplicationController
      include Paginatable

      # Every other LibraryError is a conflict with the book's current state.
      LIBRARY_ERROR_STATUS = {
        LibraryError::BookNotFound => :not_found,
        LibraryError::BorrowingNotFound => :not_found,
        LibraryError::ReaderNotFound => :unprocessable_content
      }.freeze

      before_action :reject_null_bytes

      rescue_from LibraryError do |error|
        render_error(LIBRARY_ERROR_STATUS.fetch(error.class, :conflict), error.code, error.message)
      end

      rescue_from ActiveRecord::RecordInvalid do |error|
        render_error(:unprocessable_content, "validation_failed", "Validation failed", error.record.errors.to_hash)
      end

      rescue_from ActiveRecord::LockWaitTimeout, ActiveRecord::Deadlocked, ActiveRecord::QueryCanceled,
        ActiveRecord::SerializationFailure do
        render_error(:service_unavailable, "busy", "The record is busy, please try again")
      end

      rescue_from ActionController::ParameterMissing do |error|
        render_error(:bad_request, "bad_request", "Missing or invalid parameter: #{error.param}")
      end

      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_error(:bad_request, "bad_request", "Request body is not valid JSON")
      end

      private

      # PostgreSQL text cannot hold a null byte; passing one on ends in a 500.
      def reject_null_bytes
        return unless null_byte?(request.parameters)

        render_error(:bad_request, "bad_request", "Parameters must not contain null bytes")
      end

      def null_byte?(value)
        case value
        when Hash then null_byte?(value.values)
        when Array then value.any? { |item| null_byte?(item) }
        when String then value.include?("\0")
        end
      end

      # `expect` also lets numbers and booleans through, and they would be saved as text.
      def expect_strings(root, fields)
        attributes = params.expect(root => fields)
        fields.each { |field| require_type(field, params[root][field], String, NilClass) }
        attributes
      end

      def require_type(name, value, *types)
        raise ActionController::ParameterMissing, name unless types.any? { |type| value.is_a?(type) }
      end

      def find_book(serial_number)
        Book.kept.find_by(serial_number: serial_number) || raise(LibraryError::BookNotFound)
      end

      def render_error(status, code, message, details = nil)
        render status: status, json: { error: { code: code, message: message, details: details }.compact }
      end
    end
  end
end

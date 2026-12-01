module Api
  module V1
    class BaseController < ApplicationController
      rescue_from LibraryError do |error|
        render_error(error.status, error.code, error.message)
      end

      rescue_from ActiveRecord::RecordInvalid do |error|
        render_error(:unprocessable_content, "validation_failed", "Validation failed", error.record.errors.to_hash)
      end

      # Concurrent requests can both pass validation; the unique index rejects one.
      rescue_from ActiveRecord::RecordNotUnique do
        render_error(:conflict, "conflict", "The record conflicts with an existing one")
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

      def find_book(serial_number)
        Book.kept.find_by(serial_number: serial_number) || raise(LibraryError::BookNotFound)
      end

      def render_error(status, code, message, details = nil)
        render status: status, json: { error: { code: code, message: message, details: details }.compact }
      end
    end
  end
end

# Business rule violations. Each carries the HTTP status the API answers with;
# the error code in the response is derived from the class name.
class LibraryError < StandardError
  def status = :conflict
  def code = self.class.name.demodulize.underscore

  class BookNotFound < self
    def status = :not_found
    def message = "Book not found"
  end
end

class ApplicationJob < ActiveJob::Base
  # Redis is not part of the database transaction: without this a worker could
  # pick up a job before the data is committed, or after it was rolled back.
  self.enqueue_after_transaction_commit = true
end

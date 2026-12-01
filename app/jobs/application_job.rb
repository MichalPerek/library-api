class ApplicationJob < ActiveJob::Base
  MAX_ATTEMPTS = 6
  FIRST_RETRY_AFTER = 15 # seconds

  # Otherwise a worker could pick up a job before its data is committed.
  self.enqueue_after_transaction_commit = true

  # Error retries finish before the next scan, 15 minutes later.
  retry_on StandardError, attempts: MAX_ATTEMPTS, wait: ->(executions) { ApplicationJob.retry_delay(executions) }

  # Active Job retries; Sidekiq only receives the job for its dead set.
  sidekiq_options retry: 0

  def self.retry_delay(executions)
    delay = FIRST_RETRY_AFTER * (2**(executions - 1))

    delay + rand(0.0..(delay * 0.2))
  end
end

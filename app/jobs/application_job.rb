class ApplicationJob < ActiveJob::Base
  MAX_ATTEMPTS = 6
  FIRST_RETRY_AFTER = 15 # seconds

  # Redis is not part of the database transaction: without this a worker could
  # pick up a job before the data is committed, or after it was rolled back.
  self.enqueue_after_transaction_commit = true

  # Exponential backoff: about 15s, 30s, 1m, 2m and 4m, under 10 minutes in all,
  # so the retries are over before the next scheduled scan.
  retry_on StandardError, attempts: MAX_ATTEMPTS, wait: ->(executions) { ApplicationJob.retry_delay(executions) }

  # Active Job does the retrying. When it gives up, the job goes straight to
  # Sidekiq's dead set instead of being retried again by Sidekiq.
  sidekiq_options retry: 0

  # The delay doubles with each attempt. The random extra (up to 20%) keeps jobs
  # that failed together from all retrying at the same instant.
  def self.retry_delay(executions)
    delay = FIRST_RETRY_AFTER * (2**(executions - 1))

    delay + rand(0.0..(delay * 0.2))
  end
end

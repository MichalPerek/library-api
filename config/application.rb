require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"

Bundler.require(*Rails.groups)

module LibraryApi
  class Application < Rails::Application
    config.load_defaults 8.1

    config.autoload_lib(ignore: %w[assets tasks])

    # The library's own zone: it decides when a due date starts and ends, and
    # so when reminders go out. Times are stored in UTC either way.
    config.time_zone = ENV.fetch("LIBRARY_TIME_ZONE", "Europe/Warsaw")

    config.api_only = true

    config.active_job.queue_adapter = :solid_queue
  end
end

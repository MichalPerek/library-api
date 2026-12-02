source "https://rubygems.org"

gem "rails", "~> 8.1.4", ">= 8.1.4.1"
gem "pg", "~> 1.1"
gem "puma", ">= 5.0"
gem "bootsnap", require: false
gem "solid_queue", "~> 1.7"
gem "mission_control-jobs", "~> 1.3" # dashboard for the jobs, at /jobs
gem "propshaft" # serves the dashboard's CSS and JavaScript
gem "rswag-ui", "~> 2.17" # Swagger UI
gem "ostruct" # rswag-ui needs it; Ruby 4.0 no longer bundles it
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "rspec-rails", "~> 8.1"
  gem "factory_bot_rails", "~> 6.5"
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "rubocop-rails-omakase", require: false
end

# Development image, not meant for production.
FROM docker.io/library/ruby:4.0.10-slim

WORKDIR /app

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/*

COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle install

RUN useradd --create-home --uid 1000 rails
COPY --chown=rails:rails . .
RUN mkdir -p log tmp/pids && chown -R rails:rails log tmp db
USER rails

ENTRYPOINT ["bin/docker-entrypoint"]
CMD ["bin/rails", "server", "-b", "0.0.0.0"]

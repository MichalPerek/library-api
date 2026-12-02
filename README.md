# Library API

A JSON API for library staff to manage books, readers and loans, and to remind readers by
email before a book is due.

## Overview

- **Stack:** Ruby 4.0, Rails 8.1 (API mode), PostgreSQL 18, Solid Queue, RSpec, Docker Compose
- **Books and readers**
  - Add, list, show and delete books
  - Register and list readers
- **Loans**
  - Borrow a book (due in 30 days) and return it
  - A book is on loan to one reader at a time
  - Per-book loan history, with an `overdue` flag
- **Reminders**
  - Two emails per loan: three days before the due date, and on it
  - Sent by background jobs
  - A read-only endpoint shows each loan's reminders and their state

## Run locally

- **Prerequisites:** Docker with Compose
- **Start:**
  ```sh
  docker compose up
  ```
  - API: <http://localhost:3000/api/v1>
  - Demo data (four books, two readers, three loans) is seeded automatically
  - After pulling new code: `docker compose up --build`
  - `docker compose down -v` deletes all data
- **Tests:**
  ```sh
  docker compose run --rm web bundle exec rspec
  ```
- **Reminder demo:** runs on the real queue and workers, at any time of day
  ```sh
  docker compose exec web bin/rails runner script/demo.rb
  ```
  - Adds two loans
  - Shows one reminder sent, one taken over from a dead worker, and one given up as too late
  - Queuing everything again changes nothing

## Quick links

- **Swagger UI (OpenAPI):** <http://localhost:3000/api-docs>
- **Mission Control (jobs dashboard):** <http://localhost:3000/jobs>
- **Email previews:** <http://localhost:3000/rails/mailers>
- **Postman collection:** [`docs/postman/library-api.postman_collection.json`](docs/postman/library-api.postman_collection.json)
  - Import: *Import*, then choose the file. No environment needed: `baseUrl` defaults to `http://localhost:3000/api/v1`
  - *Endpoints* folder: one request per endpoint
  - *Demo: book lifecycle* folder: *Run folder* to see a whole loan lifecycle
    - It creates its own readers and book, so it can be repeated
    - Each request says what to expect; there are no automated checks

## Architecture

![Architecture](docs/diagrams/01-architecture.png)

- **Architecture:** the API and its services, PostgreSQL holding the data and the job queue, and the background workers

![Data model](docs/diagrams/02-data-model.png)

- **Data model:** four tables; a borrowing links one book to one reader and owns two reminders

![Reminder workflow](docs/diagrams/03-reminder-workflow.png)

- **Reminder workflow:** the borrowing and return code writes reminders through the reminders service, a cron job finds the due ones, and mail workers send them
- More detail (API contract, concurrency, reminder internals): [`docs/architecture.md`](docs/architecture.md)

## Key design decisions

- **Loans**
  - **Borrowing is its own entity**
    - Each loan has its own record, so history is kept
    - Availability is derived from loans, not stored in a second place
  - **Row locks and a unique index**
    - Borrow, return and delete lock the book row
    - A partial unique index allows one active loan per book
    - Together they stop concurrent requests from double-lending a book
  - **Returns name the borrowing**
    - Repeating or delaying a return is safe
    - It cannot close the next reader's loan
  - **Soft deletion**
    - A deleted book disappears from the API, its history stays in the database
    - A borrowed book cannot be deleted
- **Reminders**
  - **Reminders are rows, not queued jobs**
    - State, attempts and last error live in PostgreSQL, so delivery is visible
    - A lost job or crashed worker only delays a reminder: the next scan finds it again
  - **Randomized delivery window**
    - Many books fall due on the same day, for example when the school year ends
    - Each reminder gets a random time between local midnight and 05:00
    - The email spreads over the night instead of one burst, and readers still have it before their day starts
  - **One worker per reminder**
    - A worker claims a reminder with a single atomic `UPDATE` that also checks it is still due
    - When workers race, only one `UPDATE` changes the row, so only one sends
    - Every later write names that claim, so a worker that lost it changes nothing
  - **Retry with backoff and jitter**
    - A failed send waits 15 minutes, then twice as long each time, plus up to 20% at random
    - Reminders that failed together do not retry together
    - After six attempts the reminder is marked `failed`
  - **Separate worker pools**
    - The scan has a worker of its own, so slow email cannot delay it
- **Platform**
  - **PostgreSQL and Solid Queue**
    - Jobs live in the same database: no Redis or other service to run
    - Enough throughput for a library
  - **Configurable time zone**
    - Libraries differ, so each deployment sets `LIBRARY_TIME_ZONE` (default `Europe/Warsaw`)
    - Due dates and reminder windows follow local calendar time
    - Timestamps are stored in UTC

## Scaling reminder delivery

- **More threads:** raise `threads` for the `mailers` worker in `config/queue.yml` (5 today)
  - Each thread needs a database connection, so raise `DB_POOL` with it
- **More processes:** add `processes: N` to that worker, or run more copies of `bin/jobs`
  - Workers need no coordination: a reminder is claimed with one atomic `UPDATE`, so only one gets it
- **More machines:** drop `SOLID_QUEUE_IN_PUMA` from `web` and run `bin/jobs` as its own service on the same image
  - Web and job capacity then scale separately
  - All workers share the one database, which is the shared limit
- **The scan stays small:** it only finds due reminders (indexed) and enqueues one job each, in batches, so one scanner thread is enough
- **Limits**
  - The email provider's rate limit comes first (see limitations)
  - No load figures are claimed: it is designed to scale this way, but it is not benchmarked

## Assumptions and limitations

- **Scope**
  - No authentication, as the assignment allows: anyone with access sees readers' names and emails
  - A serial number is one physical copy, so a book's title and author live on the same record
    - A library with several copies of a title would split this into a title (catalog entry) and its copies (units)
    - Loans would then point at a copy, and availability would be counted per title
  - One library per deployment: the time zone, loan length (30 days) and reminder timing are fixed settings
    - Serving several libraries would add a library record that owns books, readers and loans
    - Its settings (time zone, loan length, reminder timing) would then be read per library instead of globally
- **Email**
  - Emails are logged, not delivered
  - Delivery is not exactly-once: a worker that dies after an email left, before it was saved, sends it again
  - A return while an email is being sent cannot recall that email
  - Higher volumes would need rate limiting towards the email provider
- **API**
  - Lists use offset pagination, so a list that changes between requests can repeat or skip an item

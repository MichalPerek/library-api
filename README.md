# Library API

A JSON API for library staff to manage books, readers and loans.
Ruby 4.0, Rails 8.1, PostgreSQL 18, Sidekiq, RSpec.

## Run

```sh
docker compose up
```

API: <http://localhost:3000>, with demo data; interactive docs (OpenAPI):
<http://localhost:3000/api-docs>. Reachable from this machine only; change the
port with `WEB_PORT`. After changing or pulling code run
`docker compose up --build`. `docker compose down -v` deletes all data.

## API

Paths start with `/api/v1`.

```text
GET, POST    /books                           list with status, add
GET, DELETE  /books/:serial_number            show with history, delete
POST         /books/:serial_number/borrowing
POST         /books/:serial_number/return
GET, POST    /readers
```

```sh
B=localhost:3000/api/v1 H='Content-Type: application/json'

curl -H "$H" $B/books -d '{"serial_number":"000123","title":"Ulysses","author":"James Joyce"}'
curl -H "$H" $B/books/000123/borrowing -d '{"card_number":"200001"}'
curl $B/books/000123
ID=$(curl -s $B/books/000123 | sed -E 's/.*"current_borrowing":\{"id":([0-9]+).*/\1/')
curl -H "$H" $B/books/000123/return -d "{\"borrowing_id\":$ID}"
```

`borrowing_id` is the book's `current_borrowing.id`.

Text fields, including six-digit serial and card numbers, must be JSON strings (a
number or boolean gives `400`); `borrowing_id` may be a number or a string. A
`null` field when adding a book or reader gives `422`. Maximum lengths after
trimming, also database constraints: title 500, author 255, name 255, email 254.
Titles and names cannot contain control characters such as line breaks (`422`).

Errors are `{"error": {"code": "...", "message": "..."}}`, plus `details` on
validation errors. A taken serial number, card number or email is a
`validation_failed`, even when two requests race.

- `400 bad_request`: mistyped field, invalid JSON, null byte, a body with no
  book or reader fields at all, or a missing `card_number` or `borrowing_id`
- `404 book_not_found`; `422 validation_failed`, `reader_not_found`
- `409 book_already_borrowed`, `book_not_borrowed`, `book_borrowed`,
  `borrowing_not_current`
- `503 busy`: lock or statement timeout, deadlock, serialization conflict; safe
  to retry

Unknown routes and unparseable requests (bad encoding, conflicting parameters,
malformed headers) use another shape; a few contrived ones give `500`.

## Concurrency

With book `000123` returned, one request gets `201` and five get `409`:

```sh
for i in 1 2 3 4 5 6; do
  curl -s -o /dev/null -w '%{http_code}\n' localhost:3000/api/v1/books/000123/borrowing \
    -H 'Content-Type: application/json' -d '{"card_number":"200002"}' &
done; wait
```

- Borrow, return and delete first lock the book row (`SELECT ... FOR UPDATE`),
  so they take turns per book, even across app servers on one database.
- A unique index also limits each book to one active loan. Only the lock stops
  delete racing borrow.
- Designed for `READ COMMITTED`. Borrow updates the book row, so under stricter
  isolation a delete with an older view fails.
- Only the services, not the database, stop lending deleted books or deleting
  loaned ones.
- Timeouts: lock 3s, statement 15s, idle transaction 30s. `migrate` has no
  statement limit, so run long migrations with
  `docker compose run --build --rm migrate bin/rails db:migrate`, then
  `docker compose up -d`.

## Reminders

Readers are emailed three days before the due date and on it. Every 15 minutes
from 09:00 to 20:45 `worker` queues them; `mailer-worker` sends. Delivery is off
in development; each email is logged. Previews:
<http://localhost:3000/rails/mailers>.

See it run on Sidekiq, at any time of day:

```sh
docker compose exec web bin/rails runner script/demo.rb
```

It checks that both recurring jobs are registered, adds two loans (due today and
in three days), waits for both emails, queues them again to show that nothing is
resent, and prints how to read the emails in the log.

Delivery is not exactly-once: a reminder can be sent twice or, rarely, not at all.

- A job claims the reminder, sends it with no transaction or lock open, then
  marks it sent. A failed send releases its claim.
- A job that raises gets six attempts, then goes to Sidekiq's dead set. One that
  finds the reminder claimed but still due waits 11 minutes (claims expire after
  10) without using an attempt.
- A job lost in a hard crash, or unable to save its retry (Redis down), is not
  retried. Later runs queue the reminder only while due.
- So a due date reminder is lost if the app, Redis or the mail server is still
  down about 10 minutes after the day's last run. The 3-day reminder has three
  days of runs to get through.
- A crash or database error between sending and marking can cause a duplicate.

A daily 09:05 report logs, but does not resend, reminders now too late to send
(books still on loan, due in the last 7 days). It alerts nobody and may include
sent but unmarked emails. Run it:

```sh
docker compose exec web bin/rails runner ReportMissedRemindersJob.perform_now
```

## Tests

```sh
docker compose run --rm web bundle exec rspec
docker compose run --rm web bin/rubocop
docker compose run --rm web bin/brakeman
```

## Design

- Controllers handle HTTP. Each API write is a service in `app/services`, which
  owns any transaction and lock. Reads stay in controllers.
- Sidekiq gives separate queues and, with `sidekiq-cron`, the schedule. The cost
  is Redis; a database-backed queue would avoid it.
- Retries are Active Job's (Sidekiq's are off), so one short backoff ends before
  the next run. Waiting retries appear under Sidekiq's scheduled jobs.
- Two workers keep slow mail from delaying the scan; at this size one process
  reading both queues would also do.
- A sent email is marked even if its claim has expired: it did go out.
- Availability is derived from loans: no status column to disagree.
- A loan is due 30 calendar days after the borrowing date, not 720 hours later.
  The date is stored; a new loan period would not move it.
- A recurring query finds reminders; returned books drop out by themselves.

## Additions

- **Return needs `borrowing_id`** (not asked for). It stops a repeated or delayed
  return from closing the next reader's loan. It costs one read to learn the id.
- **Reader registration and list:** borrowing needs readers.
- **Delete keeps history** in the database; a borrowed book cannot be deleted.
- **`overdue` flag** and **missed reminder report**, to spot problems.

## Assumptions

- A serial number is one physical copy.
- One time zone: Europe/Warsaw.
- A missed 3-day reminder may go 1-2 days before.

## Limitations

- No authentication: anyone with access sees readers' names and emails.
- Development mode, exposing error traces; not production ready.
- No pagination (book lists and history are unbounded), loan limit or overdue
  emails.
- No editing, and no reader removal. A deleted serial number cannot be reused,
  and that book's history is hidden.
- History shows each reader's current details. If editing is added, decide
  whether loans should keep a copy.
- A borrow repeated after a return lends again.
- A return during sending does not stop that email.
- A failing address is retried by every run while due: up to 48 runs a day,
  six attempts each.

Next: authentication, editing, pagination, alerting.

# Architecture notes

The details behind the [README](../README.md): the API contract, concurrency,
the reminder pipeline, and a few choices that did not fit its short list.

## Code layout

- Controllers handle HTTP. Each API write is a service in `app/services`, which
  owns any transaction and lock. Reads stay in controllers.
- Serializers in `app/serializers` build every response body.
- Background work is two jobs in `app/jobs`: `SendDueRemindersJob` (the scan) and
  `SendReminderJob` (one email). Both only call services.

## API details

Paths start with `/api/v1`. The OpenAPI document (`public/openapi.yaml`, shown at
`/api-docs`) is the full contract; this section covers what it cannot say well.

```text
GET, POST    /books                                        list with status, add
GET, DELETE  /books/:serial_number                         show with history, delete
POST         /books/:serial_number/borrowings              borrow
PATCH        /books/:serial_number/borrowings/:id          {"status": "returned"}
GET          /books/:serial_number/borrowings/:id/reminders   read-only
GET, POST    /readers                                      list, register
```

**Borrowing and returning** both reply with the borrowing. `:id` is its `id`, also
shown as the book's `current_borrowing.id`. Returning is idempotent: repeating it
answers `200` with the borrowing and its original `returned_at`, and writes
nothing. A borrowing of another book, or an unknown id, is `404`. `returned` is the
only status accepted (`422` otherwise), and no other field can be changed.

**Pagination.** Lists (`/books`, `/readers`, and a book's `borrowings`) take
`?page=2&per_page=50` (default 100 per page, at most 500). Each reply has
`"pagination": {"page", "per_page", "total", "total_pages"}`. A page past the end
is empty; a `page` or `per_page` that is not a positive whole number is `400`.
The reminders list is not paged: a borrowing has two.

**Input.** Text fields, including six-digit serial and card numbers, must be JSON
strings (a number or boolean gives `400`). A `null` field when adding a book or
reader gives `422`. Maximum lengths after trimming, also database constraints:
title 500, author 255, name 255, email 254. Titles and names cannot contain
control characters such as line breaks (`422`).

**Errors** are `{"error": {"code": "...", "message": "..."}}`, plus `details` on
validation errors. A taken serial number, card number or email is a
`validation_failed`, even when two requests race.

- `400 bad_request`: mistyped field, invalid JSON, null byte, a body with no book
  or reader fields at all, or a missing `card_number` or `status`
- `404 book_not_found`, `borrowing_not_found`; `422 validation_failed`,
  `reader_not_found`
- `409 book_already_borrowed`, `book_borrowed`
- `503 busy`: lock or statement timeout, deadlock, serialization conflict; safe to
  retry

Unknown routes and unparseable requests (bad encoding, conflicting parameters,
malformed headers) use another shape; a few contrived ones give `500`.

## Concurrency

With book `000123` returned, one request gets `201` and five get `409`:

```sh
for i in 1 2 3 4 5 6; do
  curl -s -o /dev/null -w '%{http_code}\n' localhost:3000/api/v1/books/000123/borrowings \
    -H 'Content-Type: application/json' -d '{"card_number":"200002"}' &
done; wait
```

![Borrowing: one lock per book](diagrams/borrowing-lock.png)

- Borrow, return and delete first lock the book row (`SELECT ... FOR UPDATE`), so
  they take turns per book, even across app servers on one database.
- Simultaneous returns of one borrowing take turns: the first sets `returned_at`,
  the rest find it set and change nothing.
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

Readers are emailed three days before the due date and on it. PostgreSQL holds
every reminder (table `reminders`, two per borrowing) and is the source of truth.
Each reminder gets a random send time between local midnight and 05:00 of its
day. Every 30 minutes, day and night, Solid Queue scans for due reminders and a
mail worker sends them. Sent, cancelled and failed reminders stay, as a record.

![Reminder workflow](diagrams/03-reminder-workflow.png)

- Borrowing creates both reminders in its own transaction. Returning cancels the
  ones not yet sent in the return's transaction.
- A job claims a reminder with one `UPDATE`, so only one worker gets it, and sends
  with no transaction or lock open. The result is saved only if the worker still
  holds that claim, so a stale worker cannot overwrite a newer claim or a
  cancellation.
- It checks again before sending: a returned book is cancelled, and a reminder
  past its window (the early one at the due date, the due date one when that day
  ends) would be wrong, so it is marked `failed` and logged (`gave up`).
- A failed send goes back to `pending`, with the reason in `last_error`, for a scan
  at least 15, 30, 60, 120 and 240 minutes later, plus up to 20% at random so a
  burst of failures does not return at once. After six attempts it is `failed`.
  Even the latest first send gets all six attempts within its day. Attempts are
  counted when a worker claims the row, so repeated scans or a dying worker cannot
  restart them. Active Job retries nothing.
- A claim expires after 10 minutes. The next scan takes over a reminder whose
  worker died, and counts that as an attempt.
- While a reminder's job waits or runs, another for it is discarded, so scans
  during a backlog do not pile up copies. The claim still stops a second email.
- Scans missed while the app is stopped are skipped; the next finds everything.

**Delivery is not exactly-once.** A worker that dies after the email left but
before it was saved sends it again after the claim expires, and so does one that
outlives its claim. A return during sending does not stop that email. Provider
idempotency keys would narrow this and are not built. A reminder that is down for
its whole window (app or mail server) is `failed`: find them with
`Reminder.failed`, or the `gave up` lines in the `web` log. A crashed job is kept
in `solid_queue_failed_executions`; the next scan retries its reminder anyway.

A new kind of reminder (an overdue notice, say) is one more entry in
`Reminder::SCHEDULE`, one enum value and one mailer method. It is not built.

## Design choices

- **Solid Queue** keeps jobs as rows in the reminders' database: one store, no
  Redis to run or lose, and far more throughput than a library needs. Sidekiq
  would fit much higher volume, or where Redis already runs.
- **One schedule, one retry mechanism:** the reminder row, found by a query, not
  jobs queued weeks ahead. A job that fails or is lost only delays its reminder.
- **Two worker pools** (`config/queue.yml`): one thread for `default` (the scan),
  five for `mailers`, so slow mail cannot delay the scan. Under load, drop
  `SOLID_QUEUE_IN_PUMA` from `web` and add a service on the same image running
  `bin/jobs`.
- **Availability is derived** from loans: no status column to disagree.
- **A loan is due 30 calendar days** after the borrowing date, not 720 hours
  later. The date is stored; a new loan period would not move it.
- **Time zone:** `LIBRARY_TIME_ZONE` (default `Europe/Warsaw`), an IANA name such
  as `America/New_York`. It decides when a due date starts and ends; times are
  stored in UTC. An unknown name stops the app at boot.

## Additions beyond the brief

- **Return names the borrowing.** A repeated or delayed return cannot close the
  next reader's loan. It costs one read to learn the id.
- **Reader registration and list:** borrowing needs readers.
- **Delete keeps history** in the database; a borrowed book cannot be deleted.
- **`overdue` flag**, `failed` reminders with their reason, and the read-only
  reminders endpoint, to spot problems.

## More limitations

- A serial number is one physical copy. A deleted serial number cannot be reused,
  and that book's history is hidden.
- No editing, and no reader removal. History shows each reader's current details.
  If editing is added, decide whether loans should keep a copy.
- A borrow repeated after a return lends again. Returns are idempotent; borrows
  are not. Idempotency keys for `POST` would fix that and are not built.
- A missed 3-day reminder may go 1-2 days before.
- A failing address is tried six times, over eight to ten hours, then given up on.
- Development mode, exposing error traces; not production ready.

## Deploy

`render.yaml` is a [Render](https://render.com) Blueprint (free plan): one web
service built from `Dockerfile.production`, running the API and the jobs together,
plus one Postgres. Reminder emails are logged, not sent. A free service sleeps
when idle, and reminders only run while it is awake.

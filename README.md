# Library API

A JSON API for library staff to manage books, register readers, lend and take
back books, and remind readers about due dates by email.

Ruby 4.0, Rails 8.1 (API mode), PostgreSQL 18, Sidekiq with Redis, RSpec.

## Running it

Requires Docker with Compose v2 or newer. No `.env` file or keys are needed.

```sh
docker compose up
```

The API listens on <http://localhost:3000> (use `WEB_PORT=3001 docker compose up`
if the port is taken).

| Service         | Role                                              |
|-----------------|---------------------------------------------------|
| `db`            | PostgreSQL                                        |
| `redis`         | Job queues                                        |
| `migrate`       | Runs once: prepares the database, loads demo data |
| `web`           | The API                                           |
| `worker`        | Reminder schedule and the scan for due loans      |
| `mailer-worker` | Sends email                                       |

The source code is copied into the image, so after changing it run
`docker compose up --build`. `docker compose down -v` resets the data.

## API

Books are addressed by serial number and readers by card number. Both are
six-digit numbers sent as **strings**, so leading zeros are preserved.

| Method | Path                                      | Purpose                            |
|--------|-------------------------------------------|------------------------------------|
| GET    | `/api/v1/books`                           | All books with their availability  |
| POST   | `/api/v1/books`                           | Add a book                         |
| GET    | `/api/v1/books/:serial_number`            | A book with its borrowing history  |
| DELETE | `/api/v1/books/:serial_number`            | Delete a book                      |
| POST   | `/api/v1/books/:serial_number/borrowing`  | Borrow                             |
| POST   | `/api/v1/books/:serial_number/return`     | Return                             |
| GET    | `/api/v1/readers`                         | All readers                        |
| POST   | `/api/v1/readers`                         | Register a reader                  |

```sh
curl localhost:3000/api/v1/books

curl -X POST localhost:3000/api/v1/books -H 'Content-Type: application/json' \
  -d '{"serial_number":"000123","title":"Ulysses","author":"James Joyce"}'

curl -X POST localhost:3000/api/v1/readers -H 'Content-Type: application/json' \
  -d '{"card_number":"000007","name":"Grace Hopper","email":"grace@example.com"}'

curl -X POST localhost:3000/api/v1/books/000123/borrowing -H 'Content-Type: application/json' \
  -d '{"card_number":"000007"}'

curl localhost:3000/api/v1/books/000123

# Use the id shown in current_borrowing.
curl -X POST localhost:3000/api/v1/books/000123/return -H 'Content-Type: application/json' \
  -d '{"borrowing_id":4}'

curl -i -X DELETE localhost:3000/api/v1/books/000123
```

Errors share one shape, with `details` present for validation errors:

```json
{ "error": { "code": "validation_failed", "message": "Validation failed",
             "details": { "serial_number": ["must be exactly six digits"] } } }
```

| Status | Codes                                                           |
|--------|-----------------------------------------------------------------|
| 400    | `bad_request` (missing parameter, invalid JSON)                 |
| 404    | `book_not_found`                                                |
| 409    | `book_already_borrowed`, `book_not_borrowed`, `book_borrowed`, `borrowing_not_current`, `conflict` |
| 422    | `validation_failed`, `reader_not_found`                         |
| 503    | `busy` (the database gave up waiting; safe to retry)            |

## Two desks, one book

Several desks, or several application servers, may act on the same book at the
same moment. On freshly loaded data book `100004` is available:

```sh
for i in 1 2 3 4 5 6; do
  curl -s -o /dev/null -w '%{http_code}\n' -X POST localhost:3000/api/v1/books/100004/borrowing \
    -H 'Content-Type: application/json' -d '{"card_number":"200002"}' &
done; wait
```

One request gets `201`, the others `409`.

- **Row lock (pessimistic).** Borrow, return and delete start with
  `SELECT ... FOR UPDATE` on the book, so for one book they run one after another
  and each sees the previous result. Other books are not affected.
- **Unique index.** A partial index allows only one active borrowing per book,
  even for code that forgets the lock. It cannot cover delete against borrow;
  the lock does.
- **Stale requests.** Return names the borrowing, so a repeated or delayed return
  cannot close the next reader's loan.
- **No endless waiting.** Lock and statement timeouts turn a stuck transaction
  into a `503`.

The lock lives in PostgreSQL, so it holds for any number of application servers
using the same primary database. A Redis lock would add a second system that can
disagree with it. Optimistic locking would add retries without protecting
anything more. `spec/models/book_concurrency_spec.rb` fails if the lock is
removed.

This relies on PostgreSQL's default `READ COMMITTED` isolation level. Callers
must not wrap these operations in a stricter transaction.

## Reminders

Every 15 minutes from 09:00 to 20:45 (Europe/Warsaw) `worker` looks for due
loans and queues one job per reminder. `mailer-worker` sends them. To see it work
without waiting, queue the check by hand. The demo data contains one loan due in
three days and one due on the day it was first loaded.

```sh
docker compose exec web bin/rails runner SendDueRemindersJob.perform_later
docker compose logs mailer-worker | grep -A8 '\[mail\]'
```

Nothing is really sent; the worker logs each email. If a scheduled run has
already sent them, they are in the log. Reminders already sent are not sent again
(`docker compose down -v` starts over). Templates can be previewed at
<http://localhost:3000/rails/mailers>.

How delivery behaves:

1. The job **claims** the reminder with a single `UPDATE`, so only one worker can
   send it, and only while the book is still on loan.
2. It sends **without any transaction or row lock**, so a slow mail server never
   blocks the desk.
3. It marks the reminder as sent. If sending fails, the claim is released and the
   job retries. A claim left by a dead worker expires after 10 minutes.

Every background job is retried with exponential backoff and jitter: six
attempts, waiting about 15s, 30s, 1m, 2m and 4m. After that it goes to Sidekiq's
dead set. A reminder that is still unsent is queued again by the next scan.

A crash between steps 2 and 3 causes a duplicate, which is better than a reminder
silently lost.

## Tests

```sh
docker compose run --rm web bundle exec rspec
docker compose run --rm web bin/rubocop
docker compose run --rm web bin/brakeman
```

## Design decisions

- **Availability is derived.** A book is borrowed when it has a borrowing without
  a return date. There is no status column that could disagree with the history.
- **Rules are also database constraints** (number formats, uniqueness, required
  fields, foreign keys, return not before borrowing, one active loan per book).
- **The due date is stored** as a calendar date in the library's time zone. A
  change of the loan period would not move existing loans.
- **Reminders are found by a recurring query**, not scheduled 27 and 30 days
  ahead. The database stays the only source of truth: returned books drop out by
  themselves, and a lost job or a missed run is picked up by a later one.
- **Sidekiq with two queues.** Scanning and sending run in separate processes, so
  each can be scaled and fail on its own. Jobs are queued only after the database
  commit.

## Additions beyond the description, and why

- **Reader registration and list.** Borrowing needs readers, and without these
  there would be no way to create one through the API.
- **Deleting keeps history.** Books are soft deleted, so past borrowings remain.
- **A borrowed book cannot be deleted**, otherwise the loan would be lost track of.
- **`overdue` flag** on borrowings, so staff can see which books are late.

## Assumptions

- Each serial number is one physical copy and is never reused, even after deletion.
- Staff type serial and card numbers; they are not generated.
- The library operates in one time zone, Europe/Warsaw.
- A deleted book is no longer visible through the API.
- The "three days before" reminder may be sent two days or one day before if the
  system was down. The due date reminder is only sent on the due date.

## Limitations

- No authentication or authorisation, as the description allows.
- The Docker setup runs in development mode and is not production ready.
- Lists are not paginated.
- No overdue notices after the due date.
- The due date reminder is lost if it cannot be sent by the end of that day, for
  example when the workers are down or fail during the last run.
- A book returned at the very moment its reminder is being sent still gets it.
- An address that always fails is retried by every later run in its window.
- A repeated *borrow* request that arrives after the book was returned lends it
  again. Idempotency keys would prevent this.
- Sidekiq without the paid edition can lose a job that is running during a hard
  crash. The next scan queues it again.
- Readers cannot be edited or removed.

## When it grows

| Change                                     | Add it when                                          |
|--------------------------------------------|------------------------------------------------------|
| Keyset pagination on the lists             | There are a few thousand books or readers            |
| More `mailer-worker` processes, rate limit | Reminders take long to send, or the provider limits  |
| PgBouncer and a connection budget          | Processes approach the Postgres connection limit     |
| Titles separate from copies, branches      | Several branches, or several copies per title        |
| Reservations with an expiry time           | Readers can reserve remotely                         |
| Search indexes (trigram or full text)      | Searching by title or author is needed               |
| Read replica for lists and history         | Reads dominate and slightly stale data is acceptable |
| Idempotency keys                           | Clients retry writes automatically                   |

Adding branches keeps the locking valid as long as all of them write to one
primary database. Branches working offline would need conflict resolution.

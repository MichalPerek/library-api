# Library API

A JSON API for library staff to manage books, register readers, lend and take
back books, and remind readers about due dates by email.

Ruby 4.0, Rails 8.1 (API mode), PostgreSQL 18, Solid Queue, RSpec.

## Running it

Requires Docker with Compose v2 or newer. No `.env` file or keys are needed.

```sh
docker compose up
```

The API listens on <http://localhost:3000> (use `WEB_PORT=3001 docker compose up`
if the port is taken).

| Service   | Role                                              |
|-----------|---------------------------------------------------|
| `db`      | PostgreSQL                                        |
| `migrate` | Runs once: prepares the database, loads demo data |
| `web`     | The API                                           |
| `worker`  | Background jobs and the reminder schedule         |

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

curl -X POST localhost:3000/api/v1/books/000123/return

curl -i -X DELETE localhost:3000/api/v1/books/000123
```

Errors share one shape, with `details` present for validation errors:

```json
{ "error": { "code": "validation_failed", "message": "Validation failed",
             "details": { "serial_number": ["must be exactly six digits"] } } }
```

| Status | Codes                                                                     |
|--------|---------------------------------------------------------------------------|
| 400    | `bad_request` (missing parameter, invalid JSON)                           |
| 404    | `book_not_found`                                                          |
| 409    | `book_already_borrowed`, `book_not_borrowed`, `book_borrowed`, `conflict` |
| 422    | `validation_failed`, `reader_not_found`                                   |

## Reminders

The worker looks for due loans every hour from 09:00 to 20:00 (Europe/Warsaw).
To see it work without waiting, run the check by hand. The demo data contains one
loan due in three days and one due on the day it was first loaded.

```sh
docker compose exec web bin/rails runner SendDueRemindersJob.perform_now
docker compose logs worker | grep -A8 '\[mail\]'
```

Nothing is really sent; the worker logs each email. Reminders already sent are not
sent again (`docker compose down -v` starts over). Templates can be previewed at
<http://localhost:3000/rails/mailers>.

## Tests

```sh
docker compose run --rm web bundle exec rspec
docker compose run --rm web bin/rubocop
docker compose run --rm web bin/brakeman
```

## Design decisions

- **Availability is derived.** A book is borrowed when it has a borrowing without
  a return date. There is no status column that could disagree with the history.
- **Double borrowing is prevented twice.** Borrow, return and delete lock the book
  row, so they cannot interleave. A partial unique index additionally guarantees
  one active borrowing per book, whatever code writes to the table.
- **Rules are also database constraints** (number formats, uniqueness, required
  fields, foreign keys, return not before borrowing).
- **The due date is stored** as a calendar date in the library's time zone. A
  change of the loan period would not move existing loans.
- **Reminders are found by a recurring query**, not scheduled 27 and 30 days
  ahead. The database stays the only source of truth: returned books drop out by
  themselves and a missed run is picked up by a later one.
- **Delivery is at-least-once.** A reminder is marked as sent in the same
  transaction that sends it. A crash in between causes a duplicate, which is
  better than a reminder silently lost.
- **Solid Queue** keeps jobs in PostgreSQL, so no Redis is needed.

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

## Limitations and next steps

- No authentication or authorisation, as the description allows.
- The Docker setup runs in development mode and is not production ready.
- Lists are not paginated.
- No overdue notices after the due date. If the system is down for the whole due
  date, that reminder is skipped.
- A repeated "return" request that arrives after the book was lent again would
  close the new loan. Idempotency keys, or returning a specific borrowing, would
  prevent it.
- Readers cannot be edited or removed.
- Possible features: renewals, reservations, fines, several copies per title.

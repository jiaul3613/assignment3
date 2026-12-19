# EventHive (B8A3) — PostgreSQL Database Schema, Seed Data & Analytical Queries

A comprehensive PostgreSQL reference and implementation guide for the **EventHive** ticket booking platform (**B8A3**), covering relational schema design, ERD specifications, database triggers for business rules, sample seed data (Dhaka `UTC+06:00`, `BDT`), and the four required reporting queries.

---

## Table of Contents

1. [Overview & Architecture](#1-overview--architecture)
2. [Entity-Relationship Overview (ERD)](#2-entity-relationship-overview-erd)
3. [Database Schema (`CREATE TABLE` & Triggers)](#3-database-schema-create-table--triggers)
   - [Users Table & Timestamp Trigger](#31-users-table--timestamp-trigger)
   - [Events Table & Seat/Price Rules](#32-events-table--seatprice-rules)
   - [Bookings Table & Booking Lifecycle Triggers](#33-bookings-table--booking-lifecycle-triggers)
4. [Sample Seed Data](#4-sample-seed-data)
   - [Users Seed Data](#41-users-seed-data)
   - [Events Seed Data](#42-events-seed-data)
   - [Bookings Seed Data](#43-bookings-seed-data)
5. [Part 2 · Required PostgreSQL Queries](#5-part-2--required-postgresql-queries)
   - [Query 1 · Booking History](#query-1--booking-history)
   - [Query 2 · Events With No Booking History](#query-2--events-with-no-booking-history)
   - [Query 3 · Available Tech Events](#query-3--available-tech-events)
   - [Query 4 · Ticket Sales and Revenue](#query-4--ticket-sales-and-revenue)
6. [Expected Query Results Summary](#6-expected-query-results-summary)

---

## 1. Overview & Architecture

EventHive models event hosting and ticket reservations across three core relational entities in **PostgreSQL**:

- **`users`**: Stores platform accounts (`attendee` by default, or `organizer`) with unique emails and hashed passwords. Both roles can book tickets, but an `organizer` cannot book tickets for an event they organize themselves.
- **`events`**: Stores scheduled events in Dhaka time (`UTC+06:00`) with Bangladeshi Taka (`BDT`) pricing (`NUMERIC(10, 2)`), seat capacity (`total_seats` and `available_seats`), and foreign key ownership (`organizer_id` → `users.id`). Duplicate event titles across different events are permitted.
- **`bookings`**: Tracks individual reservations (`tickets_booked`, historical `total_price`, and `status` in `'confirmed'` or `'cancelled'`). A user may book the same event multiple times, historical totals remain immutable when event ticket prices change later, and cancellations restore seats while keeping booking history and excluding cancelled rows from ticket sales and revenue.

---

## 2. Entity-Relationship Overview (ERD)

### Relationships & Cardinality

- **`users (1) ──< events (0..N)`** via `events.organizer_id` → `users.id` (`ON DELETE RESTRICT`). Each event belongs to one organizer.
- **`users (1) ──< bookings (0..N)`** via `bookings.attendee_id` → `users.id` (`ON DELETE RESTRICT`). Each booking is made by one user (attendee or another organizer), and a user may hold multiple bookings for the same event.
- **`events (1) ──< bookings (0..N)`** via `bookings.event_id` → `events.id` (`ON DELETE RESTRICT`). Each booking reserves tickets for one event.

### ERD Summary by Entity

#### `users`
| Column | Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `SERIAL` / `INT` | **PK**, `NOT NULL` |
| `name` | `VARCHAR(100)` | `NOT NULL` |
| `email` | `VARCHAR(255)` | **UNIQUE**, `NOT NULL` |
| `password` | `VARCHAR(255)` | `NOT NULL` (hashed password, e.g., bcrypt/Argon2) |
| `role` | `VARCHAR(20)` | `NOT NULL`, `DEFAULT 'attendee'`, `CHECK (role IN ('attendee', 'organizer'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` (auto-refreshed on `UPDATE`) |

#### `events`
| Column | Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `SERIAL` / `INT` | **PK**, `NOT NULL` |
| `title` | `VARCHAR(200)` | `NOT NULL` (duplicates allowed across events) |
| `description` | `TEXT` | `NOT NULL` |
| `category` | `VARCHAR(100)` | `NOT NULL` |
| `date` | `TIMESTAMPTZ` | `NOT NULL` (date and time, e.g., `UTC+06:00`) |
| `location` | `VARCHAR(255)` | `NOT NULL` |
| `total_seats` | `INT` | `NOT NULL`, `CHECK (total_seats > 0)` |
| `available_seats` | `INT` | `NOT NULL`, `CHECK (available_seats >= 0 AND available_seats <= total_seats)` |
| `price` | `NUMERIC(10, 2)` | `NOT NULL`, `CHECK (price >= 0)` (BDT) |
| `organizer_id` | `INT` | **FK** → `users(id)`, `NOT NULL` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` (auto-refreshed on `UPDATE`) |

#### `bookings`
| Column | Type | Constraints / Notes |
| :--- | :--- | :--- |
| `id` | `SERIAL` / `INT` | **PK**, `NOT NULL` |
| `event_id` | `INT` | **FK** → `events(id)`, `NOT NULL` |
| `attendee_id` | `INT` | **FK** → `users(id)`, `NOT NULL` |
| `tickets_booked` | `INT` | `NOT NULL`, `CHECK (tickets_booked >= 1)` |
| `total_price` | `NUMERIC(10, 2)` | `NOT NULL`, `CHECK (total_price >= 0)` (snapshot at booking time) |
| `status` | `VARCHAR(20)` | `NOT NULL`, `DEFAULT 'confirmed'`, `CHECK (status IN ('confirmed', 'cancelled'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT NOW()` (auto-refreshed on `UPDATE`) |

---

## 3. Database Schema (`CREATE TABLE` & Triggers)

### 3.1 `users` Table & Timestamp Trigger

```sql
CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL, -- Stores hashed password (bcrypt / Argon2)
    role VARCHAR(20) NOT NULL DEFAULT 'attendee'
        CHECK (role IN ('attendee', 'organizer')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_users_updated_at
BEFORE UPDATE ON users
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();
```

### 3.2 `events` Table & Seat/Price Rules

```sql
CREATE TABLE events (
    id SERIAL PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    category VARCHAR(100) NOT NULL,
    date TIMESTAMPTZ NOT NULL,
    location VARCHAR(255) NOT NULL,
    total_seats INT NOT NULL CHECK (total_seats > 0),
    available_seats INT NOT NULL,
    price NUMERIC(10, 2) NOT NULL CHECK (price >= 0),
    organizer_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_available_seats_range
        CHECK (available_seats >= 0 AND available_seats <= total_seats)
);

CREATE OR REPLACE FUNCTION set_initial_available_seats()
RETURNS TRIGGER AS $$
BEGIN
    NEW.available_seats = NEW.total_seats;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_events_initial_seats
BEFORE INSERT ON events
FOR EACH ROW
EXECUTE FUNCTION set_initial_available_seats();

CREATE TRIGGER trg_events_updated_at
BEFORE UPDATE ON events
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();
```

### 3.3 `bookings` Table & Booking Lifecycle Triggers

```sql
CREATE TABLE bookings (
    id SERIAL PRIMARY KEY,
    event_id INT NOT NULL REFERENCES events(id) ON DELETE RESTRICT,
    attendee_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    tickets_booked INT NOT NULL CHECK (tickets_booked >= 1),
    total_price NUMERIC(10, 2) NOT NULL CHECK (total_price >= 0),
    status VARCHAR(20) NOT NULL DEFAULT 'confirmed'
        CHECK (status IN ('confirmed', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE FUNCTION handle_new_booking()
RETURNS TRIGGER AS $$
DECLARE
    v_price NUMERIC(10, 2);
    v_available INT;
    v_organizer_id INT;
BEGIN
    SELECT price, available_seats, organizer_id
    INTO v_price, v_available, v_organizer_id
    FROM events
    WHERE id = NEW.event_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Event % does not exist.', NEW.event_id;
    END IF;

    IF v_organizer_id = NEW.attendee_id THEN
        RAISE EXCEPTION 'An organizer cannot book tickets for their own event.';
    END IF;

    IF NEW.tickets_booked > v_available THEN
        RAISE EXCEPTION 'Not enough available seats. Requested: %, Available: %',
            NEW.tickets_booked, v_available;
    END IF;

    NEW.total_price = NEW.tickets_booked * v_price;
    NEW.status = 'confirmed';

    UPDATE events
    SET available_seats = available_seats - NEW.tickets_booked
    WHERE id = NEW.event_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_bookings_before_insert
BEFORE INSERT ON bookings
FOR EACH ROW
EXECUTE FUNCTION handle_new_booking();

CREATE OR REPLACE FUNCTION handle_booking_update()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();

    IF OLD.status = 'confirmed' AND NEW.status = 'cancelled' THEN
        UPDATE events
        SET available_seats = available_seats + OLD.tickets_booked
        WHERE id = OLD.event_id;
    ELSIF OLD.status = 'cancelled' AND NEW.status = 'confirmed' THEN
        RAISE EXCEPTION 'A cancelled booking cannot be reverted to confirmed.';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_bookings_before_update
BEFORE UPDATE ON bookings
FOR EACH ROW
EXECUTE FUNCTION handle_booking_update();
```

---

## 4. Sample Seed Data

> **Note for Seeding Pre-Populated Seat Counts and Historical Totals:** When inserting seed rows where `available_seats` and historical `total_price` values are already computed (such as Event `104` changing price from `300.00` to `350.00` after booking `7`), temporarily disable `trg_events_initial_seats` and `trg_bookings_before_insert` during the seed load, then re-enable them afterward.

### 4.1 Users Seed Data

```sql
INSERT INTO users (name, email, password, role)
VALUES
    ('Farah Ahmed', 'farah@example.com', '$2b$12$R9h/cIPz0gi.URNNX3kh2OPST9/PgBkqquzi.Ss7KIUgO2t0jWMUW', 'organizer'),
    ('Sami Khan',   'sami@example.com',  '$2b$12$EixZaYVK1fsbw1ZfbX3OXePaWxn96p36WQoeG6Lruj3vjPGga31lW', 'organizer'),
    ('Nadia Islam', 'nadia@example.com', '$2b$12$7Q8x9yZ0a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6q7r8s9t0u1v2w', 'attendee'),
    ('Arif Rahman', 'arif@example.com',  '$2b$12$K9l8m7n6o5p4q3r2s1t0u9v8w7x6y5z4a3b2c1d0e9f8g7h6i5j4k', 'attendee'),
    ('Jui Roy',     'jui@example.com',   '$2b$12$M1n2o3p4q5r6s7t8u9v0w1x2y3z4a5b6c7d8e9f0g1h2i3j4k5l6m', 'attendee');
```

### 4.2 Events Seed Data

```sql
ALTER TABLE events DISABLE TRIGGER trg_events_initial_seats;

INSERT INTO events (
    id,
    title,
    description,
    category,
    date,
    location,
    total_seats,
    available_seats,
    price,
    organizer_id
)
OVERRIDING SYSTEM VALUE
VALUES
    (101, 'SQL Bootcamp',   'Hands-on SQL session covering relational modeling and queries.', 'tech',     '2027-02-12 10:00:00+06', 'Dhaka',      12, 6,  500.00, 1),
    (102, 'Acoustic Night', 'Live evening acoustic music performance in Dhaka.',            'music',    '2027-02-08 18:00:00+06', 'Dhaka',      10, 5,  800.00, 2),
    (103, 'Git Workshop',   'Practical Git workflows, branching, and collaboration.',       'tech',     '2027-02-01 09:00:00+06', 'Online',     20, 20, 0.00,   1),
    (104, 'SQL Bootcamp',   'Intensive SQL training session hosted in Chattogram.',         'tech',     '2027-02-20 10:00:00+06', 'Chattogram', 6,  0,  350.00, 2),
    (105, 'Design Lab',     'Interactive UI/product design workshop in Khulna.',          'workshop', '2027-02-18 15:00:00+06', 'Khulna',     25, 25, 350.00, 1),
    (106, 'Cloud Basics',   'Foundational cloud computing session online.',                 'tech',     '2027-01-31 14:00:00+06', 'Online',     15, 15, 250.00, 2),
    (107, 'Photo Walk',     'Guided outdoor photography walk in Sylhet.',                 'workshop', '2027-02-14 08:00:00+06', 'Sylhet',     10, 5,  600.00, 2);

SELECT setval(pg_get_serial_sequence('events', 'id'), COALESCE((SELECT MAX(id) FROM events), 1));

ALTER TABLE events ENABLE TRIGGER trg_events_initial_seats;
```

### 4.3 Bookings Seed Data

```sql
ALTER TABLE bookings DISABLE TRIGGER trg_bookings_before_insert;

INSERT INTO bookings (
    id,
    event_id,
    attendee_id,
    tickets_booked,
    total_price,
    status
)
OVERRIDING SYSTEM VALUE
VALUES
    (1,  101, 3, 2, 1000.00, 'confirmed'),
    (2,  102, 4, 4, 3200.00, 'confirmed'),
    (3,  101, 2, 1, 500.00,  'confirmed'),
    (4,  104, 3, 1, 300.00,  'confirmed'),
    (5,  102, 3, 1, 800.00,  'cancelled'),
    (6,  101, 5, 3, 1500.00, 'confirmed'),
    (7,  104, 4, 2, 600.00,  'confirmed'),
    (8,  102, 1, 1, 800.00,  'confirmed'),
    (9,  104, 5, 1, 350.00,  'confirmed'),
    (10, 106, 4, 2, 500.00,  'cancelled'),
    (11, 104, 3, 2, 700.00,  'confirmed'),
    (12, 101, 4, 2, 1000.00, 'cancelled'),
    (13, 107, 3, 2, 1200.00, 'confirmed'),
    (14, 107, 5, 2, 1200.00, 'confirmed'),
    (15, 107, 1, 1, 600.00,  'confirmed');

SELECT setval(pg_get_serial_sequence('bookings', 'id'), COALESCE((SELECT MAX(id) FROM bookings), 1));

ALTER TABLE bookings ENABLE TRIGGER trg_bookings_before_insert;
```

---

## 5. Part 2 · Required PostgreSQL Queries

### Query 1 · Booking History
Returns every booking (including `cancelled`), joined across `bookings`, `users`, and `events`, ordered by `booking_id` ascending.

```sql
SELECT
    b.id AS booking_id,
    u.name AS attendee_name,
    e.id AS event_id,
    e.title AS event_title,
    b.tickets_booked,
    b.total_price,
    b.status
FROM bookings AS b
INNER JOIN users AS u
    ON b.attendee_id = u.id
INNER JOIN events AS e
    ON b.event_id = e.id
ORDER BY b.id ASC;
```

### Query 2 · Events With No Booking History
Finds events with zero rows in `bookings` using `NOT EXISTS` (an event with only cancelled bookings still has booking history), ordered by `event_id` ascending.

```sql
SELECT
    e.id AS event_id,
    e.title,
    e.category
FROM events AS e
WHERE NOT EXISTS (
    SELECT 1
    FROM bookings AS b
    WHERE b.event_id = e.id
)
ORDER BY e.id ASC;
```

### Query 3 · Available Tech Events
Finds `tech` events with `available_seats >= 1` starting on or after `2027-02-01 09:00:00+06`, sorted by `date ASC, id ASC`.

```sql
SELECT
    id AS event_id,
    title,
    available_seats,
    price
FROM events
WHERE category = 'tech'
  AND available_seats >= 1
  AND date >= '2027-02-01 09:00:00+06'::timestamptz
ORDER BY date ASC, id ASC;
```

### Query 4 · Ticket Sales and Revenue
Reports events with strictly more than two `confirmed` bookings (`HAVING COUNT(b.id) > 2`), keeping events with identical titles separate via `GROUP BY e.id, e.title`, excluding cancelled bookings, and ordering by `revenue DESC, e.id ASC`.

```sql
SELECT
    e.id AS event_id,
    e.title,
    COUNT(b.id) AS confirmed_bookings,
    SUM(b.tickets_booked) AS tickets_sold,
    SUM(b.total_price) AS revenue
FROM events AS e
INNER JOIN bookings AS b
    ON b.event_id = e.id
WHERE b.status = 'confirmed'
GROUP BY e.id, e.title
HAVING COUNT(b.id) > 2
ORDER BY revenue DESC, e.id ASC;
```

---

## 6. Expected Query Results Summary

- **Query 1:** Returns all `15` bookings (`1` through `15`), including cancelled bookings `5`, `10`, and `12`, with historical totals (`300.00` and `600.00` on bookings `4` and `7` for event `104`).
- **Query 2:** Returns event `103` (`Git Workshop`, `tech`) and event `105` (`Design Lab`, `workshop`). Event `106` (`Cloud Basics`) is excluded because booking `10` exists in `bookings` (`cancelled`).
- **Query 3:** Returns event `103` (`Git Workshop`, `available_seats = 20`, `price = 0.00`) first, followed by event `101` (`SQL Bootcamp`, `available_seats = 6`, `price = 500.00`). Event `104` has `0` available seats and event `106` starts on `2027-01-31`.
- **Query 4:** Returns events `101` (`confirmed_bookings = 3`, `tickets_sold = 6`, `revenue = 3000.00`), `107` (`confirmed_bookings = 3`, `tickets_sold = 5`, `revenue = 3000.00`), and `104` (`confirmed_bookings = 4`, `tickets_sold = 6`, `revenue = 1950.00`). Event `102` has only `2` confirmed bookings so it is excluded.

# EventHive API

**EventHive** is a RESTful backend API built with **Express 5**, **TypeScript**, and **PostgreSQL** (`pg`). It provides JWT-based authentication, Zod request validation, and endpoints for managing users, events, and ticket bookings.

## Database Table Relationships

EventHive uses a relational PostgreSQL schema with three core tables: `users`, `events`, and `bookings`.

### Entity Relationships

- **`users` → `events` (One-to-Many):**  
  One user (organizer/host) can create multiple events, while each event belongs to a single creator (`events.created_by` / `organizer_id` references `users.id`).
- **`users` → `bookings` (One-to-Many):**  
  One user can make multiple ticket bookings, while each booking is linked to one user (`bookings.user_id` references `users.id`).
- **`events` → `bookings` (One-to-Many):**  
  One event can have multiple ticket bookings, while each booking is for one specific event (`bookings.event_id` references `events.id`).

### Relationship Diagram

```text
users (1) ──────< (N) events
  │
  └──────────────< (N) bookings >────── (1) events
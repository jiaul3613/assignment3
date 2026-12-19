
CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL, -- Stores hashed password (e.g., bcrypt/Argon2)
    role VARCHAR(20) NOT NULL DEFAULT 'attendee' 
        CHECK (role IN ('attendee', 'organizer')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


CREATE TABLE events (
    id SERIAL PRIMARY KEY,
    title VARCHAR(200) NOT NULL, -- Not UNIQUE: different events can share a title
    description TEXT NOT NULL,
    category VARCHAR(100) NOT NULL,
    date TIMESTAMPTZ NOT NULL, -- Stores both date and time with timezone
    location VARCHAR(255) NOT NULL,
    total_seats INT NOT NULL CHECK (total_seats > 0),
    available_seats INT NOT NULL,
    price NUMERIC(10, 2) NOT NULL CHECK (price >= 0),
    organizer_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Ensures available_seats stays between 0 and total_seats, inclusive
    CONSTRAINT chk_available_seats_range 
        CHECK (available_seats >= 0 AND available_seats <= total_seats)
);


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


INSERT INTO users (name, email, password, role)
VALUES
    ('Farah Ahmed', 'farah@example.com', '$2b$12$R9h/cIPz0gi.URNNX3kh2OPST9/PgBkqquzi.Ss7KIUgO2t0jWMUW', 'organizer'),
    ('Sami Khan',   'sami@example.com',  '$2b$12$EixZaYVK1fsbw1ZfbX3OXePaWxn96p36WQoeG6Lruj3vjPGga31lW', 'organizer'),
    ('Nadia Islam', 'nadia@example.com', '$2b$12$7Q8x9yZ0a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6q7r8s9t0u1v2w', 'attendee'),
    ('Arif Rahman', 'arif@example.com',  '$2b$12$K9l8m7n6o5p4q3r2s1t0u9v8w7x6y5z4a3b2c1d0e9f8g7h6i5j4k', 'attendee'),
    ('Jui Roy',     'jui@example.com',   '$2b$12$M1n2o3p4q5r6s7t8u9v0w1x2y3z4a5b6c7d8e9f0g1h2i3j4k5l6m', 'attendee');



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

-- Advance the sequence so future inserts don't collide with IDs 101-107
SELECT setval(pg_get_serial_sequence('events', 'id'), COALESCE((SELECT MAX(id) FROM events), 1));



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

-- Advance the sequence so future inserts don't collide with IDs 1-15
SELECT setval(pg_get_serial_sequence('bookings', 'id'), COALESCE((SELECT MAX(id) FROM bookings), 1));


https://drawsql.app/teams/jiaul-hoque/diagrams/booknest





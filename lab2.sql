-- 1. СОЗДАНИЕ СХЕМЫ БАЗЫ ДАННЫХ

CREATE TABLE IF NOT EXISTS users (
  user_id UUID PRIMARY KEY,
  email VARCHAR(255) NOT NULL UNIQUE,
  password_hash VARCHAR(200) NOT NULL,
  is_host BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS places (
  place_id UUID PRIMARY KEY,
  host_user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  title VARCHAR(200) NOT NULL,
  description TEXT,
  place_type VARCHAR(50),
  address_line VARCHAR(200),
  city VARCHAR(100),
  country VARCHAR(100),
  created_at TIMESTAMP NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bookings (
  booking_id UUID PRIMARY KEY,
  place_id UUID NOT NULL REFERENCES places(place_id) ON DELETE CASCADE,
  guest_user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  check_in DATE NOT NULL,
  check_out DATE NOT NULL,
  status VARCHAR(20) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS reviews (
  review_id UUID PRIMARY KEY,
  place_id UUID NOT NULL REFERENCES places(place_id) ON DELETE CASCADE,
  author_user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  rating INTEGER NOT NULL,
  review_text TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

-- 2. НАПОЛНЕНИЕ БАЗЫ ДАННЫХ

INSERT INTO users (user_id, email, password_hash, is_host, created_at, updated_at) VALUES
  ('1', 'host1@email.com', 'hash1', TRUE, NOW(), NOW()),
  ('2', 'guest1@email.com', 'hash2', FALSE, NOW(), NOW()),
  ('3', 'host2@email.com', 'hash3', TRUE, NOW(), NOW());

INSERT INTO places (place_id, host_user_id, title, description, place_type, address_line, city, country, created_at, updated_at) VALUES
  ('101', '1', 'Nice Apartment', 'downtown', 'Apartment', 'Lenina 1', 'Moscow', 'Russia', NOW(), NOW()),
  ('102', '3', 'Cozy House', 'suburbs', 'House', 'Pushkina 12', 'Moscow', 'Russia', NOW(), NOW());

INSERT INTO bookings (booking_id, place_id, guest_user_id, check_in, check_out, status, created_at, updated_at) VALUES
  ('201', '101', '2', '2025-12-01', '2025-12-05', 'confirmed', NOW(), NOW());

INSERT INTO reviews (review_id, place_id, author_user_id, rating, review_text, created_at, updated_at) VALUES
  ('301', '101', '2', 5, 'Great stay!', NOW(), NOW());

-- 3. ПРОСТЫЕ DML-ОПЕРАЦИИ

INSERT INTO users (user_id, email, password_hash, is_host, created_at, updated_at)
VALUES ('4', 'newguest@email.com', 'hash4', FALSE, NOW(), NOW());

UPDATE bookings
SET status = 'cancelled'
WHERE booking_id = '201';

DELETE FROM reviews
WHERE rating < 3;

-- 4. ЗАПРОСЫ С АГРЕГАЦИЕЙ

SELECT COUNT(*) AS total_users FROM users;

SELECT place_id, AVG(rating) AS avg_rating
FROM reviews
GROUP BY place_id;

SELECT status, COUNT(*) AS count
FROM bookings
GROUP BY status
HAVING COUNT(*) > 0;

SELECT p.title, COUNT(r.review_id) as review_count
FROM places p
LEFT JOIN reviews r ON p.place_id = r.place_id
GROUP BY p.place_id, p.title
ORDER BY review_count DESC
LIMIT 3;

-- 5. ЗАПРОСЫ С СОЕДИНЕНИЯМИ ТАБЛИЦ

SELECT b.booking_id, p.title, u.email, b.check_in, b.check_out, b.status
FROM bookings b
INNER JOIN places p ON b.place_id = p.place_id
INNER JOIN users u ON b.guest_user_id = u.user_id;

SELECT u.email as host_email, AVG(r.rating) as avg_rating
FROM users u
INNER JOIN places p ON u.user_id = p.host_user_id
INNER JOIN reviews r ON p.place_id = r.place_id
WHERE u.is_host = TRUE
GROUP BY u.user_id, u.email;

-- 6. СОЗДАНИЕ ПРЕДСТАВЛЕНИЙ

CREATE OR REPLACE VIEW place_avg_rating AS
SELECT p.place_id, p.title, AVG(r.rating) AS avg_rating
FROM places p
LEFT JOIN reviews r ON p.place_id = r.place_id
GROUP BY p.place_id, p.title;

CREATE OR REPLACE VIEW top_hosts_by_places AS
SELECT u.user_id, u.email, COUNT(p.place_id) as total_places
FROM users u
LEFT JOIN places p ON u.user_id = p.host_user_id
WHERE u.is_host = TRUE
GROUP BY u.user_id
ORDER BY total_places DESC
LIMIT 5;

CREATE OR REPLACE VIEW booking_full_info AS
SELECT b.booking_id, b.status, p.title as place_title, u.email as guest_email, b.check_in, b.check_out
FROM bookings b
INNER JOIN places p ON b.place_id = p.place_id
INNER JOIN users u ON b.guest_user_id = u.user_id;

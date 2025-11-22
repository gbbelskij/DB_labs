-- 1.1

CREATE OR REPLACE FUNCTION add_user_safe(
    p_email VARCHAR,
    p_password_hash VARCHAR,
    p_is_host BOOLEAN DEFAULT FALSE
) RETURNS TEXT AS $$
DECLARE
    v_user_id UUID := uuid_generate_v4();
BEGIN
    INSERT INTO users(user_id, email, password_hash, is_host, created_at, updated_at)
    VALUES (v_user_id, p_email, p_password_hash, p_is_host, NOW(), NOW());

    RETURN 'Пользователь успешно зарегистрирован, id = ' || v_user_id;

EXCEPTION
    WHEN unique_violation THEN
        -- системная ошибка 23505 -> бизнес-сообщение
        RETURN 'Бизнес-ошибка: такой email уже зарегистрирован, выберите другой';
    WHEN foreign_key_violation THEN
        RETURN 'Бизнес-ошибка: нарушена ссылка внешнего ключа при регистрации пользователя';
    WHEN OTHERS THEN
        RETURN 'Неизвестная ошибка при регистрации пользователя: ' || SQLERRM;
END;
$$ LANGUAGE plpgsql;


-- 1.2
CREATE OR REPLACE FUNCTION create_booking_safe(
    p_place_id      UUID,
    p_guest_user_id UUID,
    p_check_in      DATE,
    p_check_out     DATE
) RETURNS TEXT AS $$
DECLARE
    v_booking_id UUID := uuid_generate_v4();
BEGIN
    -- простая бизнес‑проверка дат
    IF p_check_in >= p_check_out THEN
        RETURN 'Бизнес-ошибка: дата выезда должна быть позже даты заезда';
    END IF;

    -- проверка существования пользователя-гостя
    IF NOT EXISTS (SELECT 1 FROM users WHERE user_id = p_guest_user_id) THEN
        RETURN 'Бизнес-ошибка: гость с таким id не найден';
    END IF;

    -- проверка существования жилья
    IF NOT EXISTS (SELECT 1 FROM places WHERE place_id = p_place_id) THEN
        RETURN 'Бизнес-ошибка: жильё с таким id не найдено';
    END IF;

    -- проверка на пересечение дат по месту
    IF EXISTS (
        SELECT 1
        FROM bookings b
        WHERE b.place_id = p_place_id
          AND (b.check_in, b.check_out) OVERLAPS (p_check_in, p_check_out)
          AND b.status IN ('pending','confirmed')
    ) THEN
        RETURN 'Бизнес-ошибка: на выбранные даты жильё уже забронировано';
    END IF;

    INSERT INTO bookings(booking_id, place_id, guest_user_id,
                         check_in, check_out, status, created_at, updated_at)
    VALUES (v_booking_id, p_place_id, p_guest_user_id,
            p_check_in, p_check_out, 'pending', NOW(), NOW());

    RETURN 'Бронирование создано, id = ' || v_booking_id;

EXCEPTION
    WHEN foreign_key_violation THEN
        RETURN 'Бизнес-ошибка: указаны некорректные идентификаторы места или пользователя';
    WHEN unique_violation THEN
        RETURN 'Бизнес-ошибка: такое бронирование уже существует (уникальное ограничение)';
    WHEN OTHERS THEN
        RETURN 'Неизвестная ошибка при создании бронирования: ' || SQLERRM;
END;
$$ LANGUAGE plpgsql;


-- 1.3
CREATE OR REPLACE FUNCTION get_user_stats(p_user_id UUID)
RETURNS TABLE(
    total_bookings INTEGER,
    avg_guest_rating NUMERIC
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        (SELECT COUNT(*) FROM bookings b
         WHERE b.guest_user_id = p_user_id),
        (SELECT AVG(r.rating)::NUMERIC
         FROM reviews r
         WHERE r.author_user_id = p_user_id);
END;
$$ LANGUAGE plpgsql;


-- 2.1
CREATE OR REPLACE FUNCTION trg_bookings_check_status()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status NOT IN ('pending','confirmed','cancelled') THEN
        RAISE EXCEPTION 'Некорректный статус бронирования: %', NEW.status
            USING ERRCODE = 'P0001',
                  MESSAGE  = 'Бизнес-ошибка: статус должен быть pending / confirmed / cancelled';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER bookings_check_status
BEFORE INSERT OR UPDATE ON bookings
FOR EACH ROW EXECUTE FUNCTION trg_bookings_check_status();


-- 2.2
ALTER TABLE places
    ADD COLUMN IF NOT EXISTS booking_count INTEGER NOT NULL DEFAULT 0;

CREATE OR REPLACE FUNCTION trg_places_booking_counter()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE places
        SET booking_count = booking_count + 1
        WHERE place_id = NEW.place_id;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE places
        SET booking_count = booking_count - 1
        WHERE place_id = OLD.place_id;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER places_booking_counter
AFTER INSERT OR DELETE ON bookings
FOR EACH ROW EXECUTE FUNCTION trg_places_booking_counter();


-- 3.1 проверка функций
SELECT add_user_safe('newguest@email.com', 'hash_new', FALSE);

SELECT add_user_safe('newguest@email.com', 'hash_dup', FALSE);

SELECT create_booking_safe('101', '2', '2025-12-10', '2025-12-15');

SELECT create_booking_safe('101', '2', '2025-12-20', '2025-12-15');

SELECT create_booking_safe('00000000-0000-0000-0000-000000000000', '2',
                           '2025-12-10', '2025-12-15');

SELECT * FROM get_user_stats('2');


-- 3.2 проверка триггеров
INSERT INTO bookings(booking_id, place_id, guest_user_id,
                     check_in, check_out, status, created_at, updated_at)
VALUES (uuid_generate_v4(), '101', '2',
        '2025-12-01', '2025-12-03', 'confirmed', NOW(), NOW());

INSERT INTO bookings(booking_id, place_id, guest_user_id,
                     check_in, check_out, status, created_at, updated_at)
VALUES (uuid_generate_v4(), '101', '2',
        '2025-12-05', '2025-12-07', 'invalid_status', NOW(), NOW());

DELETE FROM bookings
WHERE place_id = '101'
  AND check_in = '2025-12-01'
  AND check_out = '2025-12-03';
SELECT place_id, booking_count FROM places WHERE place_id = '101';


INSERT INTO reviews(review_id, place_id, author_user_id, rating, review_text,
                    created_at, updated_at)
VALUES (uuid_generate_v4(), '101', '2', 5, 'Nice!', NOW(), NOW());

UPDATE reviews
SET rating = 4
WHERE place_id = '101' AND author_user_id = '2'
LIMIT 1;

DELETE FROM reviews
WHERE place_id = '101' AND author_user_id = '2'
LIMIT 1;

SELECT * FROM review_audit ORDER BY action_at DESC;

-- =====================================================================
-- АИС ГАИ, БД gai_db. Миграция 001
--   0) Автомобиль."Тип" (enum) - заполняется по таблицам подтипов
--   1) У каждого подтипа: "Тип" + CHECK + составной FK ("id_Автомобиля","Тип")
--      (прежний одиночный FK на "Гос_номер" заменяется новым)
--   2) Город id = 19 (дубль «Новосибирск») удаляется, ссылки уходят на id = 1
--   3) Уникальные названия в Город и Улица (без учёта регистра и пробелов по краям)
--
-- Запускать от владельца таблиц (postgres). Одна транзакция: при любой
-- ошибке не применится ничего. Повторный запуск безопасен.
-- =====================================================================
BEGIN;

SET LOCAL search_path = maindatabase, public;

-- ---------------------------------------------------------------------
-- 0) Тип автомобиля
-- ---------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
                   WHERE n.nspname = 'maindatabase' AND t.typname = 'enum_тип_тс') THEN
        CREATE TYPE maindatabase."enum_тип_тс" AS ENUM
            ('Легковой', 'Грузовой', 'Автобус', 'Микроавтобус',
             'Мотоцикл', 'Трактор', 'Прицеп', 'Полуприцеп');
    END IF;
END $$;

ALTER TABLE maindatabase."Автомобиль"
    ADD COLUMN IF NOT EXISTS "Тип" maindatabase."enum_тип_тс";

-- Значения enum совпадают с именами таблиц подтипов, поэтому тип берём из имени таблицы.
-- Сначала проверяем, что ни одно авто не лежит сразу в двух таблицах подтипов
DO $$
DECLARE
    dup text;
BEGIN
    SELECT string_agg(gn, ', ') INTO dup FROM (
        SELECT "id_Автомобиля" AS gn FROM (
            SELECT "id_Автомобиля" FROM maindatabase."Легковой"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Грузовой"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Автобус"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Микроавтобус"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Мотоцикл"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Трактор"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Прицеп"
            UNION ALL SELECT "id_Автомобиля" FROM maindatabase."Полуприцеп"
        ) u
        WHERE "id_Автомобиля" IS NOT NULL
        GROUP BY "id_Автомобиля" HAVING count(*) > 1
    ) d;
    IF dup IS NOT NULL THEN
        RAISE EXCEPTION 'Авто присутствуют сразу в нескольких таблицах подтипов: %', dup;
    END IF;
END $$;

UPDATE maindatabase."Автомобиль" a
SET "Тип" = s.tip
FROM (
    SELECT "id_Автомобиля" AS gn, 'Легковой'::maindatabase."enum_тип_тс" AS tip FROM maindatabase."Легковой"
    UNION ALL SELECT "id_Автомобиля", 'Грузовой'      FROM maindatabase."Грузовой"
    UNION ALL SELECT "id_Автомобиля", 'Автобус'       FROM maindatabase."Автобус"
    UNION ALL SELECT "id_Автомобиля", 'Микроавтобус'  FROM maindatabase."Микроавтобус"
    UNION ALL SELECT "id_Автомобиля", 'Мотоцикл'      FROM maindatabase."Мотоцикл"
    UNION ALL SELECT "id_Автомобиля", 'Трактор'       FROM maindatabase."Трактор"
    UNION ALL SELECT "id_Автомобиля", 'Прицеп'        FROM maindatabase."Прицеп"
    UNION ALL SELECT "id_Автомобиля", 'Полуприцеп'    FROM maindatabase."Полуприцеп"
) s
WHERE s.gn = a."Гос_номер" AND a."Тип" IS NULL;

-- Цель составного FK: пара (Гос_номер, Тип) должна быть уникальной (она тривиально такая,
-- потому что Гос_номер - первичный ключ)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conname = 'uq_авто_номер_тип'
                     AND conrelid = 'maindatabase."Автомобиль"'::regclass) THEN
        ALTER TABLE maindatabase."Автомобиль"
            ADD CONSTRAINT "uq_авто_номер_тип" UNIQUE ("Гос_номер", "Тип");
    END IF;
END $$;

-- NOT NULL ставим, только если у всех авто тип определился. Авто без строки в таблице
-- подтипа остаются с NULL (БД это допускает), о них сообщается в NOTICE
DO $$
DECLARE
    untyped text;
BEGIN
    SELECT string_agg("Гос_номер", ', ') INTO untyped
    FROM maindatabase."Автомобиль" WHERE "Тип" IS NULL;

    IF untyped IS NULL THEN
        ALTER TABLE maindatabase."Автомобиль" ALTER COLUMN "Тип" SET NOT NULL;
    ELSE
        RAISE NOTICE 'Автомобили без строки в таблице подтипа (Тип = NULL, NOT NULL не ставился): %', untyped;
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- 1) Подтипы: столбец "Тип", CHECK и составной FK
--    Тип в подтипе всегда равен имени его таблицы, по умолчанию подставляется сам,
--    поэтому INSERT в подтип указывать его не обязан.
--    FK ("id_Автомобиля","Тип") -> Автомобиль("Гос_номер","Тип") гарантирует, что строка
--    в таблице подтипа есть только у авто с таким же типом (то есть не более чем в одной
--    таблице подтипов). ON UPDATE CASCADE: смена госномера доходит до подтипа сама.
--    Прежние одиночные FK на "Гос_номер" удаляются: новый их полностью заменяет, а старый
--    без CASCADE блокировал бы смену госномера.
-- ---------------------------------------------------------------------
DO $$
DECLARE
    t text;
BEGIN
    FOREACH t IN ARRAY ARRAY['Легковой', 'Грузовой', 'Автобус', 'Микроавтобус',
                             'Мотоцикл', 'Трактор', 'Прицеп', 'Полуприцеп']
    LOOP
        EXECUTE format(
            'ALTER TABLE maindatabase.%I ADD COLUMN IF NOT EXISTS "Тип" maindatabase."enum_тип_тс" NOT NULL DEFAULT %L',
            t, t);

        IF NOT EXISTS (SELECT 1 FROM pg_constraint
                       WHERE conname = 'chk_' || lower(t) || '_тип'
                         AND conrelid = format('maindatabase.%I', t)::regclass) THEN
            EXECUTE format('ALTER TABLE maindatabase.%I ADD CONSTRAINT %I CHECK ("Тип" = %L)',
                           t, 'chk_' || lower(t) || '_тип', t);
        END IF;

        IF NOT EXISTS (SELECT 1 FROM pg_constraint
                       WHERE conname = lower(t) || '_авто_тип_fkey'
                         AND conrelid = format('maindatabase.%I', t)::regclass) THEN
            EXECUTE format(
                'ALTER TABLE maindatabase.%I ADD CONSTRAINT %I '
                'FOREIGN KEY ("id_Автомобиля", "Тип") '
                'REFERENCES maindatabase."Автомобиль" ("Гос_номер", "Тип") ON UPDATE CASCADE',
                t, lower(t) || '_авто_тип_fkey');
        END IF;

        EXECUTE format('ALTER TABLE maindatabase.%I DROP CONSTRAINT IF EXISTS %I',
                       t, t || '_id_Автомобиля_fkey');
    END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 2) Дубль города: «Новосибирск» с id = 19 удаляется.
--    Если на него кто-то ссылается, ссылки переносятся на id = 1.
-- ---------------------------------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM maindatabase."Город" WHERE id = 19) THEN
        IF NOT EXISTS (SELECT 1 FROM maindatabase."Город"
                       WHERE id = 1 AND lower(btrim("Название")) = 'новосибирск') THEN
            RAISE EXCEPTION 'Город id = 1 не «Новосибирск»: перенос ссылок с id = 19 остановлен';
        END IF;

        UPDATE maindatabase."Физическое_лицо"  SET "id_Города" = 1 WHERE "id_Города" = 19;
        UPDATE maindatabase."Юридическое_лицо" SET "id_Города" = 1 WHERE "id_Города" = 19;
        UPDATE maindatabase."ДТП"              SET "id_Города" = 1 WHERE "id_Города" = 19;

        DELETE FROM maindatabase."Город" WHERE id = 19;
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- 3) Уникальные названия. Индекс по выражению: «Омск», «омск» и «Омск » - одно и то же
-- ---------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS "uq_город_название"
    ON maindatabase."Город" (lower(btrim("Название")));

CREATE UNIQUE INDEX IF NOT EXISTS "uq_улица_название"
    ON maindatabase."Улица" (lower(btrim("Название")));

COMMIT;

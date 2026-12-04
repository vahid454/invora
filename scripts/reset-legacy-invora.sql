-- One-time owner-authorized reset. Run only after a verified encrypted backup.
-- The schema and migration history stay in place; all old application records go.
BEGIN;
DO $reset$
DECLARE tables text;
BEGIN
 SELECT string_agg(format('%I.%I',schemaname,tablename), ', ')
 INTO tables FROM pg_tables
 WHERE schemaname NOT IN ('pg_catalog','information_schema')
 AND tablename <> '__EFMigrationsHistory';
 IF tables IS NOT NULL THEN EXECUTE 'TRUNCATE TABLE ' || tables || ' RESTART IDENTITY CASCADE'; END IF;
END $reset$;
COMMIT;

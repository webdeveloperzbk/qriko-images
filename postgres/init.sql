-- Штатный entrypoint выполняет этот файл в POSTGRES_DB при создании кластера.
BEGIN;
-- Геометрия зон доставки и поиск по названиям продуктов.
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
COMMIT;

-- Расширения должны быть доступны сразу после первого запуска без миграций Laravel.
SELECT version(), postgis_full_version();

BEGIN;
CREATE TEMP TABLE delivery_zones (area geometry(Polygon, 4326));
CREATE INDEX delivery_zones_area_gist ON delivery_zones USING gist (area);
INSERT INTO delivery_zones VALUES (ST_GeomFromGeoJSON(
    '{"type":"Polygon","coordinates":[[[37,55],[38,55],[38,56],[37,56],[37,55]]]}'
));

-- На одной строке планировщик обычно предпочитает последовательное чтение.
SET LOCAL enable_seqscan = off;
DO $test$
DECLARE
    inside_point geometry := ST_SetSRID(ST_MakePoint(37.5, 55.5), 4326);
    edge_point geometry := ST_SetSRID(ST_MakePoint(37, 55.5), 4326);
    outside_point geometry := ST_SetSRID(ST_MakePoint(36, 55.5), 4326);
    plan json;
BEGIN
    IF EXISTS (SELECT FROM pg_available_extensions
               WHERE name IN ('postgis_raster', 'postgis_topology', 'postgis_sfcgal')) THEN
        RAISE EXCEPTION 'Unexpected optional PostGIS module';
    END IF;

    IF similarity('qriko', 'qriko') <> 1 OR ST_SRID(ST_Transform(inside_point, 3857)) <> 3857 THEN
        RAISE EXCEPTION 'pg_trgm or coordinate transform failed';
    END IF;

    -- Для Qriko граница полигона входит в зону доставки.
    IF NOT EXISTS (SELECT FROM delivery_zones WHERE ST_Covers(area, inside_point))
       OR NOT EXISTS (SELECT FROM delivery_zones WHERE ST_Covers(area, edge_point))
       OR EXISTS (SELECT FROM delivery_zones WHERE ST_Covers(area, outside_point)) THEN
        RAISE EXCEPTION 'Invalid delivery zone result';
    END IF;

    EXECUTE 'EXPLAIN (FORMAT JSON) SELECT FROM delivery_zones WHERE ST_Covers(area, $1)'
        INTO plan USING edge_point;
    IF position('delivery_zones_area_gist' in plan::text) = 0 THEN
        RAISE EXCEPTION 'Expected GiST index, got %', plan;
    END IF;
END
$test$;
ROLLBACK;

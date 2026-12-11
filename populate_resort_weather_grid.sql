
-- ============================================================
-- PROJECT: Swiss Ski Resort Recommender
-- PURPOSE: Assign each ski resort to its nearest weather grid
-- DATA SOURCE: ERA5-Land
-- ============================================================


-- ============================================================
-- 1. DATABASE SELECTION
-- ============================================================

USE skiresortrecommender;


-- ============================================================
-- 2. TABLE STRUCTURE INSPECTION
-- ============================================================

-- Inspect column names, data types, primary keys and constraints.

DESCRIBE SkiResort;
DESCRIBE WeatherGrid;
DESCRIBE ResortWeatherGrid;


-- ============================================================
-- 3. GEOGRAPHICAL COORDINATE VALIDATION
-- ============================================================

-- Inspect the coordinates of the first five ski resorts.
-- ST_AsText() converts spatial POINT objects into readable text.
-- ST_SRID() returns the spatial reference system identifier.
-- Expected SRID: 4326 (WGS 84).

SELECT
    resort_id,
    name,
    ST_AsText(coord),
    ST_SRID(coord)
FROM SkiResort
LIMIT 5;


-- Inspect the coordinates of the first five weather grids.
-- Both tables must use compatible coordinate systems
-- and consistent coordinate ordering.

SELECT
    grid_id,
    ST_AsText(grid_coord),
    ST_SRID(grid_coord)
FROM WeatherGrid
LIMIT 5;


-- ============================================================
-- 4. IDENTIFICATION OF THE NEAREST WEATHER GRID
-- ============================================================

-- CROSS JOIN generates all possible resort-grid combinations.
-- ST_Distance_Sphere() calculates geographical distance in metres.
-- PARTITION BY groups the comparisons by individual ski resort.
-- ROW_NUMBER() ranks weather grids by increasing distance.
-- In case of equal distances, the smaller grid_id is preferred.
-- WHERE rn = 1 selects the nearest grid for each resort.
-- Distances are converted from metres to kilometres.
--
-- This query previews the assignments without modifying data.

SELECT
    resort_id,
    name,
    grid_id,
    ROUND(distance_m / 1000, 2) AS distance_km
FROM (
    SELECT
        r.resort_id,
        r.name,
        w.grid_id,
        ST_Distance_Sphere(
            r.coord, w.grid_coord
        ) AS distance_m,
        ROW_NUMBER() OVER (
            PARTITION BY r.resort_id
            ORDER BY ST_Distance_Sphere(
                r.coord, w.grid_coord
            ), w.grid_id
        ) AS rn
    FROM SkiResort AS r
    CROSS JOIN WeatherGrid AS w
) AS ranked
WHERE rn = 1;


-- ============================================================
-- 5. POPULATE THE RESORTWEATHERGRID TABLE
-- ============================================================

-- Insert the nearest weather grid for each ski resort.
-- Store the resort ID, grid ID and distance in kilometres.
--
-- NOT EXISTS prevents inserting duplicate resort assignments.
-- Existing assignments are preserved.
--
-- Each resort is assigned to one weather grid.
-- Multiple resorts may share the same weather grid.

INSERT INTO ResortWeatherGrid
    (resort_id, grid_id, distance_km)
SELECT
    resort_id,
    grid_id,
    ROUND(distance_m / 1000, 2)
FROM (
    SELECT
        r.resort_id,
        w.grid_id,
        ST_Distance_Sphere(
            r.coord, w.grid_coord
        ) AS distance_m,
        ROW_NUMBER() OVER (
            PARTITION BY r.resort_id
            ORDER BY ST_Distance_Sphere(
                r.coord, w.grid_coord
            ), w.grid_id
        ) AS rn
    FROM SkiResort AS r
    CROSS JOIN WeatherGrid AS w
) AS ranked
WHERE rn = 1
AND NOT EXISTS (
    SELECT 1
    FROM ResortWeatherGrid AS existing
    WHERE existing.resort_id = ranked.resort_id
);


-- ============================================================
-- 6. STATISTICAL VALIDATION OF GRID ASSIGNMENTS
-- ============================================================

-- Calculate the total number of assigned resorts,
-- the number of unique weather grids used,
-- and descriptive statistics of the assignment distances.

SELECT
    COUNT(*) AS assigned_resorts,
    COUNT(DISTINCT grid_id) AS used_weather_grids,
    MIN(distance_km) AS min_distance_km,
    ROUND(AVG(distance_km), 2) AS avg_distance_km,
    MAX(distance_km) AS max_distance_km
FROM ResortWeatherGrid;

-- Observed results (02.12.2026):
-- Assigned resorts:     320
-- Unique weather grids: 211
-- Minimum distance:     0.04 km
-- Average distance:     3.69 km
-- Maximum distance:     6.58 km


-- ============================================================
-- 7. VALIDATION OF ASSIGNMENT COMPLETENESS
-- ============================================================

-- Identify ski resorts without an assigned weather grid.
-- LEFT JOIN retains all ski resorts, including unmatched ones.
-- NULL indicates that no corresponding assignment exists.
--
-- Expected result: 0 rows.
-- Observed result: 0 rows (validation successful).

SELECT
    r.resort_id,
    r.name
FROM SkiResort AS r
LEFT JOIN ResortWeatherGrid AS rw
    ON r.resort_id = rw.resort_id
WHERE rw.resort_id IS NULL;


-- ============================================================
-- 8. VALIDATION OF WEATHER DATA AVAILABILITY
-- ============================================================

-- Identify assigned weather grids without weather measurements.
-- DISTINCT prevents displaying the same grid multiple times.
--
-- Expected result: 0 rows.
-- Observed result: 0 rows (validation successful).
--
-- This confirms that every assigned grid has weather data,
-- but does not verify completeness across all historical dates.

SELECT DISTINCT
    rw.grid_id
FROM ResortWeatherGrid AS rw
LEFT JOIN WeatherMeasurement AS wm
    ON rw.grid_id = wm.grid_id
WHERE wm.grid_id IS NULL;


-- ============================================================
-- 9. INSPECTION OF THE POPULATED MAPPING TABLE
-- ============================================================

-- Display all records in the ResortWeatherGrid table.

SELECT *
FROM ResortWeatherGrid;


-- ============================================================
-- 10. DISPLAY GRID ASSIGNMENTS WITH RESORT NAMES
-- ============================================================

-- Join SkiResort and ResortWeatherGrid using resort_id.
-- Display resort names alongside their assigned weather grids
-- and geographical distances.

SELECT
    r.resort_id,
    r.name,
    rw.grid_id,
    rw.distance_km
FROM SkiResort AS r
JOIN ResortWeatherGrid AS rw
    ON r.resort_id = rw.resort_id
ORDER BY r.resort_id;


-- ============================================================
-- 11. DISPLAY RESORT AND WEATHER GRID COORDINATES
-- ============================================================

-- Join all three tables to inspect the geographical relationship
-- between each ski resort and its assigned weather grid.

SELECT
    r.name,
    ST_AsText(r.coord) AS resort_location,
    w.grid_id,
    ST_AsText(w.grid_coord) AS weather_location,
    rw.distance_km
FROM SkiResort AS r
JOIN ResortWeatherGrid AS rw
    ON r.resort_id = rw.resort_id
JOIN WeatherGrid AS w
    ON rw.grid_id = w.grid_id;


-- ============================================================
-- FINAL STATUS
-- ============================================================
--
-- All 320 ski resorts successfully assigned.
-- 211 unique weather grids used.
-- Assignment coverage: 100%.
-- All assigned grids contain weather measurements.
-- Original database schema preserved.
--
-- Methodological limitations:
-- 1. Grid assignment is based on geographical proximity,
--    without considering elevation differences.
-- 2. Existing assignments are not updated when rerunning
--    the insertion query.
-- 3. Historical weather time-series completeness has not
--    been independently validated.
--
-- ============================================================
-- END OF SCRIPT
-- ============================================================

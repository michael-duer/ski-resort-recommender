USE skiresortrecommender;

-- Add generated ISO calendar week columns to support
-- efficient filtering of historical measurements.

ALTER TABLE SnowMeasurement
ADD COLUMN iso_week TINYINT UNSIGNED
GENERATED ALWAYS AS (WEEK(measurement_date, 3)) STORED;

ALTER TABLE WeatherMeasurement
ADD COLUMN iso_week TINYINT UNSIGNED
GENERATED ALWAYS AS (WEEK(measurement_date, 3)) STORED;

-- Covering indexes allow weekly statistics to be calculated
-- directly from the index without additional table lookups.

CREATE INDEX idx_snow_week_covering
ON SnowMeasurement (
    iso_week,
    station_id,
    snow_depth_m,
    fresh_snow_m
);

CREATE INDEX idx_weather_week_covering
ON WeatherMeasurement (
    iso_week,
    grid_id,
    temp_avg
);
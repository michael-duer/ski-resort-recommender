USE skiresortrecommender;

-- Simulate selected user choices
SET @selected_week = 28;
SET @skiing_level = "Advanced"; -- "Beginner", "Intermediate", "Advanced"
SET @priority = "Balanced"; -- "Balanced", "Snow", "Powder", "Pistes"
SET @region = "all"; -- all, BE, GR, VS, ...

-- Min share of days with enough snow in a given week
SET @min_snow_reliability = 20;

WITH SnowStats AS (
    SELECT
        station_id,
        -- Percentage of valid days with at least 50cm snow
        AVG(snow_depth_m >= 0.50) * 100
            AS snow_reliability,
        -- Percentage of valid days with at least 20cm fresh snow
        AVG(fresh_snow_m >= 0.20) * 100
            AS powder_day_share
    FROM SnowMeasurement
    WHERE WEEK(measurement_date, 3) = @selected_week
    GROUP BY station_id
),
WeatherStats AS (
    SELECT
        grid_id,
        AVG(temp_avg) AS avg_temperature
    FROM WeatherMeasurement
    WHERE WEEK(measurement_date, 3) = @selected_week
    GROUP BY grid_id
),
ScoringWeights AS (
    -- Apply different weights based on user input
    SELECT
        CASE @priority
            WHEN 'Snow' THEN 0.7
            WHEN 'Powder' THEN 0.3
            WHEN 'Pistes' THEN 0.3
            ELSE 0.5
        END AS snow_weight,

        CASE @priority
            WHEN 'Snow' THEN 0.1
            WHEN 'Powder' THEN 0.5
            WHEN 'Pistes' THEN 0.1
            ELSE 0.2
        END AS powder_weight,

        CASE @priority
            WHEN 'Snow' THEN 0.2
            WHEN 'Powder' THEN 0.2
            WHEN 'Pistes' THEN 0.6
            ELSE 0.3
        END AS piste_weight
),
ResortInputs AS (
    SELECT
        r.resort_id,
        r.name,
        r.canton,

        -- Select piste length based on skiing level
        CASE @skiing_level
            WHEN 'Beginner' THEN r.easy_km
            WHEN 'Intermediate' THEN r.intermediate_km
            WHEN 'Advanced' THEN r.advanced_km
        END AS suitable_piste_km,

        -- Different normalization thresholds per difficulty
        CASE @skiing_level
            WHEN 'Beginner' THEN 30.0
            WHEN 'Intermediate' THEN 60.0
            WHEN 'Advanced' THEN 40.0
        END AS piste_threshold_km

    FROM SkiResort r
    WHERE @region = 'all'
       OR r.canton = @region
),
ResortStats AS (
    SELECT
        r.resort_id,
        r.name,
        r.canton,
        r.suitable_piste_km,

        ROUND(s.snow_reliability, 1) AS snow_reliability,
        ROUND(s.powder_day_share, 1) AS powder_day_share,
        ROUND(w.avg_temperature, 1) AS avg_temperature,

        -- Normalize piste length to a score between 0 and 100
        100 * LEAST(
            r.suitable_piste_km / r.piste_threshold_km,
            1
        ) AS piste_score,

        sw.snow_weight,
        sw.powder_weight,
        sw.piste_weight

    FROM ResortInputs r

    JOIN ResortSnowStation rss
        ON r.resort_id = rss.resort_id

    JOIN SnowStats s
        ON rss.station_id = s.station_id

    JOIN ResortWeatherGrid rwg
        ON r.resort_id = rwg.resort_id

    JOIN WeatherStats w
        ON rwg.grid_id = w.grid_id

    CROSS JOIN ScoringWeights sw
),
FinalScores AS (
    SELECT
        resort_id,
        name,
        canton,
        suitable_piste_km,
        snow_reliability,
        powder_day_share,
        avg_temperature,

        -- Resorts with insufficient historical snow reliability
        -- receive a score of 0 regardless of piste length
        CASE
            WHEN snow_reliability < @min_snow_reliability
                THEN 0

            ELSE ROUND(
                snow_weight * snow_reliability +
                powder_weight * powder_day_share +
                piste_weight * piste_score,
                1
            )
        END AS ski_score

    FROM ResortStats
)

SELECT *
FROM FinalScores
WHERE ski_score IS NOT NULL
ORDER BY ski_score DESC, name ASC
LIMIT 15;
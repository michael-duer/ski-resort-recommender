# ==========================================================
# Ski Resort Recommender - Load SLF snow data
#
# Source: SLF, https://measurement-data.slf.ch (CC BY 4.0)
#
# Put these files into the folder "data/" and run this
# script from the project folder:
#   data/imis_stations.csv     <- imis/stations.csv
#   data/imis_snow.csv         <- imis/data/daily_snow_values/daily_snow.csv
#   data/manual_stations.csv   <- study-plot/stations.csv
#   data/manual_snow.csv       <- study-plot/data/all-stations.csv
#
# Start MySQL with: mysql --local-infile=1 -h <host> -u <user> -p
# Requires: schema created and table SkiResort filled
# ==========================================================

USE SkiResortRecommender;


# ----------------------------------------------------------
# 1. Snow stations
# ----------------------------------------------------------

# Automatic IMIS stations (mostly 2000-3000 m)
LOAD DATA LOCAL INFILE 'data/imis_stations.csv'
INTO TABLE SnowStation
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(@network, station_code, @label, @active, @lon, @lat, altitude_m, station_type)
SET coord = ST_GeomFromText(CONCAT('POINT(', @lon, ' ', @lat, ')'), 4326, 'axis-order=long-lat');

# Manual stations (mostly 1000-2000 m), no type in the file
LOAD DATA LOCAL INFILE 'data/manual_stations.csv'
INTO TABLE SnowStation
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(@network, station_code, @label, @active, @lon, @lat, altitude_m, @type)
SET coord = ST_GeomFromText(CONCAT('POINT(', @lon, ' ', @lat, ')'), 4326, 'axis-order=long-lat'),
    station_type = 'STUDY_PLOT';


# ----------------------------------------------------------
# 2. Daily snow measurements
#    cm -> m, negative values -> 0, empty values -> NULL
# ----------------------------------------------------------

# IMIS measurements
LOAD DATA LOCAL INFILE 'data/imis_snow.csv'
INTO TABLE SnowMeasurement
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(@station_code, @date, @hyear, @hs, @hn)
SET station_id       = (SELECT station_id FROM SnowStation WHERE station_code = @station_code),
    measurement_date = DATE(LEFT(@date, 10)),
    snow_depth_m     = GREATEST(CAST(NULLIF(TRIM(@hs), '') AS DECIMAL(6,1)), 0) / 100,
    fresh_snow_m     = GREATEST(CAST(NULLIF(TRIM(@hn), '') AS DECIMAL(6,1)), 0) / 100;

# Manual measurements (about 2 million rows, takes a few minutes)
LOAD DATA LOCAL INFILE 'data/manual_snow.csv'
INTO TABLE SnowMeasurement
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(@station_code, @date, @hyear, @hs, @hn, @hnw)
SET station_id       = (SELECT station_id FROM SnowStation WHERE station_code = @station_code),
    measurement_date = DATE(LEFT(@date, 10)),
    snow_depth_m     = GREATEST(CAST(NULLIF(TRIM(@hs), '') AS DECIMAL(6,1)), 0) / 100,
    fresh_snow_m     = GREATEST(CAST(NULLIF(TRIM(@hn), '') AS DECIMAL(6,1)), 0) / 100;


# ----------------------------------------------------------
# 3. Link each resort to its best snow station
#    score = distance in km + altitude difference / 100
#    reference altitude = two-thirds up the resort
# ----------------------------------------------------------

TRUNCATE TABLE ResortSnowStation;

INSERT INTO ResortSnowStation (resort_id, station_id, distance_km, altitude_diff_m)
SELECT resort_id, station_id, distance_km, altitude_diff_m
FROM (
    SELECT r.resort_id,
           s.station_id,
           ROUND(ST_Distance_Sphere(r.coord, s.coord) / 1000, 2) AS distance_km,
           s.altitude_m - ROUND(r.base_altitude_m + 2 * (r.top_altitude_m - r.base_altitude_m) / 3) AS altitude_diff_m,
           ROW_NUMBER() OVER (
               PARTITION BY r.resort_id
               ORDER BY ST_Distance_Sphere(r.coord, s.coord) / 1000
                      + ABS(s.altitude_m - (r.base_altitude_m + 2 * (r.top_altitude_m - r.base_altitude_m) / 3)) / 100
           ) AS rn
    FROM SkiResort r
    CROSS JOIN SnowStation s
    WHERE s.station_type IN ('SNOW_FLAT', 'STUDY_PLOT')
      AND EXISTS (SELECT 1 FROM SnowMeasurement m
                  WHERE m.station_id = s.station_id AND m.snow_depth_m IS NOT NULL)
) ranked
WHERE rn = 1;


# ----------------------------------------------------------
# 4. Check
# ----------------------------------------------------------
SELECT station_type, COUNT(*) FROM SnowStation GROUP BY station_type;
SELECT COUNT(*) FROM SnowMeasurement;
SELECT COUNT(*) FROM ResortSnowStation;

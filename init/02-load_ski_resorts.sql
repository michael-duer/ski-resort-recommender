# Switch into the database
USE SkiResortRecommender;

LOAD DATA INFILE '/var/lib/mysql-files/ski-resorts.csv'
INTO TABLE SkiResort
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
# Names: Must match the database table attributes
# Order: Must match the CSV column order
# @dummy variables will be dropped
(
    @dummy1, # slug
    name,
    canton,
    municipality,
    @lat,
    @lon,
    top_altitude_m,
    base_altitude_m,
    @dummy2, # vertical
    lifts,
    @dummy3 , # liftsMapped
    piste_km,
    easy_km,
    intermediate_km,
    advanced_km,
    ski_route_km,
    @dummy4, # sledKm
    @day_pass_chf,
    dynamic_price,
    @dummy5, # magicPass
    @dummy6, # webcam
    @dummy7, # border
    @website
)
SET coord = ST_GeomFromText(
    # Convert long and lat value to coordinate of type POINT
    CONCAT('POINT(', @lon, ' ', @lat, ')'),
    4326,
    'axis-order=long-lat'
    ),
    # Handle null values
    day_pass_chf = NULLIF(TRIM(@day_pass_chf), ''),
    website = NULLIF(TRIM(@website), '');

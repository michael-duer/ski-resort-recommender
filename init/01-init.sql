# Ski Resort Recommender
CREATE DATABASE IF NOT EXISTS SkiResortRecommender;

# Switch into the database
USE SkiResortRecommender;

# Create tables
CREATE TABLE SkiResort (
    resort_id INTEGER PRIMARY KEY AUTO_INCREMENT,
    name VARCHAR(60) NOT NULL,
    canton VARCHAR(2) NOT NULL,
    municipality VARCHAR(50) NOT NULL,
    coord POINT NOT NULL SRID 4326,
    top_altitude_m INTEGER NOT NULL,
    base_altitude_m INTEGER NOT NULL,
    lifts SMALLINT UNSIGNED NOT NULL,
    piste_km DECIMAL(5,2) NOT NULL,
    easy_km DECIMAL(5,2) NOT NULL,
    intermediate_km DECIMAL(5,2) NOT NULL,
    advanced_km DECIMAL(5,2) NOT NULL,
    ski_route_km DECIMAL(5,2) NOT NULL,
    day_pass_chf DECIMAL(7,2),
    dynamic_price BOOLEAN,
    website VARCHAR(500)
);
CREATE TABLE WeatherGrid (
    grid_id INTEGER PRIMARY KEY AUTO_INCREMENT,
    grid_coord POINT NOT NULL SRID 4326
);
CREATE TABLE WeatherMeasurement (
    measurement_id INTEGER PRIMARY KEY AUTO_INCREMENT,
    grid_id INTEGER NOT NULL,
    measurement_date DATE NOT NULL,
    temp_avg FLOAT,
    wind_avg FLOAT,
    precipitation_mm FLOAT,
    
    CONSTRAINT fk_weather_grid
        FOREIGN KEY (grid_id)
        REFERENCES WeatherGrid(grid_id),

    CONSTRAINT uq_weather_grid_date
        UNIQUE (grid_id, measurement_date)
);
CREATE TABLE ResortWeatherGrid (
    resort_id INTEGER PRIMARY KEY,
    grid_id INTEGER NOT NULL,
    distance_km DECIMAL(7,2),

    CONSTRAINT fk_rwg_resort
        FOREIGN KEY (resort_id)
        REFERENCES SkiResort(resort_id),

    CONSTRAINT fk_rwg_grid
        FOREIGN KEY (grid_id)
        REFERENCES WeatherGrid(grid_id)
);
CREATE TABLE SnowStation (
    station_id INTEGER PRIMARY KEY AUTO_INCREMENT,
    station_code VARCHAR(4) NOT NULL UNIQUE,
    station_type VARCHAR(15) NOT NULL,
    coord POINT NOT NULL SRID 4326,
    altitude_m INTEGER NOT NULL
);
CREATE TABLE SnowMeasurement (
    measurement_id INTEGER PRIMARY KEY AUTO_INCREMENT,
    station_id INTEGER NOT NULL,
    measurement_date DATE NOT NULL,
    snow_depth_m FLOAT,
    fresh_snow_m FLOAT,
    
    CONSTRAINT fk_snow_station
        FOREIGN KEY (station_id)
        REFERENCES SnowStation(station_id),

    CONSTRAINT uq_snow_station_date
        UNIQUE (station_id, measurement_date)
);
CREATE TABLE ResortSnowStation (
    resort_id INTEGER PRIMARY KEY,
    station_id INTEGER NOT NULL,
    distance_km DECIMAL(7,2),
    altitude_diff_m INTEGER,
    
    CONSTRAINT fk_rss_resort
        FOREIGN KEY (resort_id)
        REFERENCES SkiResort(resort_id),

    CONSTRAINT fk_rss_station
        FOREIGN KEY (station_id)
        REFERENCES SnowStation(station_id)
);


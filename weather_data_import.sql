-- Step 1: Select the database
USE SkiResortRecommenderDB;

-- Step 2: Check the current setting
SHOW GLOBAL VARIABLES LIKE 'local_infile';

-- Step 3: Enable CSV imports
SET GLOBAL local_infile = ON;

-- Step 4: Verify the change
SHOW GLOBAL VARIABLES LIKE 'local_infile';

-- Step 5: Check the staging table
SELECT COUNT(*) FROM WeatherStaging;
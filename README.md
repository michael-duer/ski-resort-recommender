# Ski Resort Recommender

Rank ski resorts for a selected week, region, skill level, and priority. The scoring query uses historical snow and weather data along with the amount of piste terrain suited to the skier’s level.

The project setup uses `docker compose` with two containers: MySQL stores the data, and Metabase provides a web interface for exploring it.

## System Architecture

![System architecture](System_Architecture.jpg)

## Getting Started

To run this project you need [Docker installed with the Compose plugin](https://docs.docker.com/compose/install/). Create a `.env` file next to `compose.yml` with these settings. Replace the example passwords with your own.

```dotenv
MYSQL_ROOT_PASSWORD=replace-with-root-password
MYSQL_DATABASE=SkiResortRecommender
MYSQL_USER=ski_user
MYSQL_PASSWORD=replace-with-user-password
```

Start MySQL and Metabase from the project directory.

```sh
docker compose up -d
```

On first startup with an empty MySQL volume, the scripts in `init/` create the database schema and load `data/ski-resorts.csv`.

### Connect Metabase

Open Metabase in the browser on `http://localhost:3000`, complete the initial setup, and add a MySQL database using the following settings.

| Setting | Value |
|---|---|
| Host | `mysql` |
| Port | `3306` |
| Database | `SkiResortRecommender` |
| Username | `MYSQL_USER` from `.env` |
| Password | `MYSQL_PASSWORD` from `.env` |

### Access Database Inside Docker Container

```sh
docker compose exec mysql mysql -u root -p SkiResortRecommender
```

### Load Database Dump

TBD

## Database Schema

![Database schema](DB_Schema.jpg)

## Data Sources

The project integrates ski resort information, historical snow data and meteorological data to support ski resort recommendations.

### Ski Resort Data

The ski resort dataset contains geographical coordinates, elevation information and resort characteristics, including piste terrain.

The dataset is stored in:

```text
data/ski-resorts.csv
```

### Weather Data

Historical weather data were acquired from the ERA5-Land dataset through the Copernicus Climate Data Store (CDS) API.

- **Data provider:** Copernicus Climate Change Service (C3S) / ECMWF
- **Dataset:** ERA5-Land hourly data
- **Geographical coverage:** Switzerland and surrounding regions
- **Original temporal resolution:** Hourly
- **Processed temporal resolution:** Daily
- **Data format:** NetCDF and CSV
- **Data source:** https://cds.climate.copernicus.eu/

The weather data acquisition script processes the following meteorological parameters:

| Parameter | Unit |
|---|---|
| Mean air temperature | °C |
| Minimum air temperature | °C |
| Maximum air temperature | °C |
| Mean wind speed | km/h |
| Maximum hourly wind speed | km/h |
| Daily precipitation | mm |
| Mean snow depth | m |

Historical weather datasets are stored in the `era5_data/` directory.

## Weather Data Acquisition and Preprocessing

The weather data acquisition workflow consists of the following steps:

1. Retrieve historical meteorological data through the CDS API.
2. Extract geographical coordinates of ERA5-Land weather grid points.
3. Identify the nearest weather grid point for each ski resort.
4. Convert meteorological measurements into appropriate units.
5. Aggregate hourly measurements into daily values.
6. Validate the processed datasets.
7. Export weather data as CSV files.
8. Import weather data into MySQL.

Weather data are downloaded in batches to facilitate data acquisition and allow interrupted downloads to be resumed.

### Data Quality Checks

The preprocessing script includes validation checks for:

- Missing or duplicate ski resort identifiers.
- Missing geographical coordinates and elevation values.
- Ski resorts outside the selected geographical area.
- Missing precipitation measurements.
- Expected number of records per download batch.
- Previously completed download batches.

### Weather Data Acquisition Scripts

| Script | Description |
|---|---|
| `ERA5_swissskiarea_320.py` | Downloads and preprocesses historical ERA5-Land weather data. |
| `export_era5_grid_metadata.py` | Extracts geographical metadata for weather grid points. |

Access to the CDS API requires a registered Copernicus account and locally configured API credentials.

## Weather Data Integration

Weather data are integrated into the relational database using the following tables:

| Table | Description |
|---|---|
| `SkiResort` | Ski resort information and geographical coordinates. |
| `WeatherGrid` | Geographical coordinates of weather grid points. |
| `WeatherMeasurement` | Historical meteorological measurements. |
| `ResortWeatherGrid` | Spatial relationship between ski resorts and weather grid points. |

### Spatial Mapping

Each ski resort is associated with its nearest available weather grid point using the MySQL spatial function `ST_Distance_Sphere()`.

The distance between a ski resort and its corresponding weather grid point is stored in kilometres, allowing the spatial mapping to be evaluated.

This relationship enables ski resort information to be combined with historical meteorological measurements through relational SQL queries.

### SQL Scripts

| Script | Description |
|---|---|
| `init/01-init.sql` | Creates the relational database schema. |
| `init/02-load_ski_resorts.sql` | Loads the ski resort dataset. |
| `load_snow_data.sql` | Loads historical snow data. |
| `weather_data_import.sql` | Weather data import-related SQL operations. |
| `populate_resort_weather_grid.sql` | Establishes and processes spatial relationships between ski resorts and weather grid points. |
| `calc_ski_score.sql` | Calculates ski resort recommendation scores. |

## Ski Resort Recommendation

The recommendation system uses SQL queries to combine historical snow and weather conditions with ski resort characteristics.

Users can select their preferences through the Metabase interface, including:

- Selected week
- Geographical region
- Skiing skill level
- Recommendation priority

The resulting ski resort scores support comparison and ranking of suitable destinations.

## Technology Stack

| Technology | Purpose |
|---|---|
| MySQL | Relational database management |
| SQL | Data integration, spatial mapping, analytical queries and recommendation scoring |
| Metabase | Interactive dashboards and data visualization |
| Docker Compose | Deployment and container management |
| Python | Preparatory weather data acquisition and preprocessing |
| Copernicus CDS API | Historical weather data acquisition |
| Git and GitHub | Version control and collaboration |

## Repository Structure

```text
ski-resort-recommender/
├── README.md
├── .gitignore
├── compose.yml
├── DB_Schema.jpg
├── System_Architecture.jpg
├── calc_ski_score.sql
├── load_snow_data.sql
├── weather_data_import.sql
├── populate_resort_weather_grid.sql
├── ERA5_swissskiarea_320.py
├── export_era5_grid_metadata.py
│
├── init/
│   ├── 01-init.sql
│   └── 02-load_ski_resorts.sql
│
├── data/
│   └── ski-resorts.csv
│
└── era5_data/
    ├── daily_2015_2025/
    ├── daily_batches_2015_2025/
    ├── swissskiarea_320_daily_2015_2025/
    └── swissskiarea_320_daily_solar_2015_2025/
```

## Data Security and Attribution

Database passwords and API credentials must be configured locally and must not be committed to the repository.

Historical meteorological data are derived from the Copernicus Climate Change Service ERA5-Land dataset.

The analytical implementation and recommendation system are based on SQL, MySQL and Metabase. Python scripts are used for preparatory weather data acquisition and preprocessing.

# Ski Resort Recommender

Rank ski resorts for a selected week, region, skill level, and priority. The scoring query uses historical snow and weather data along with the amount of piste terrain suited to the skier’s level.

The project setup uses `docker compose` with two containers: MySQL stores the data, and Metabase provides a web interface for exploring it.

## System architecture

![System architecture](System_Architecture.jpg)

## Getting started

To run this project you need [Docker installed with the Compose plugin](https://docs.docker.com/compose/install/). Create a `.env` file next to
`compose.yml` with these settings. Replace the example passwords with your own.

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

On first startup with an empty MySQL volume, the scripts in `init/` create the
database schema and load `data/ski-resorts.csv`.

### Connect Metabase

Open Metabase in the browser on `http://localhost:3000`, complete the initial setup, and add a MySQL database using the following settings.

| Setting  | Value                        |
| -------- | ---------------------------- |
| Host     | `mysql`                      |
| Port     | `3306`                       |
| Database | `SkiResortRecommender`       |
| Username | `MYSQL_USER` from `.env`     |
| Password | `MYSQL_PASSWORD` from `.env` |

### Access database inside Docker container:

```sh
docker compose exec mysql mysql -u root -p SkiResortRecommender
```

#### Load database dump

TBD

## Database schema

![Database schema](DB_Schema.jpg)

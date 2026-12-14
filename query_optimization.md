# Query Performance Optimization

## 1. Objective

Optimize the Ski Resort Recommender query, which calculates historical snow and weather statistics for a selected ISO calendar week and ranks ski resorts according to their Ski Score. The goal is to achieve execution times suitable for an interactive Metabase dashboard.

## 2. Initial Performance Problem

The original query filtered historical measurements using:

```sql
WHERE WEEK(measurement_date, 3) = @selected_week
```

Without week-specific indexes, MySQL could not efficiently look up records for the selected week using the existing unique indexes on (`station_id`, `measurement_date`) and (`grid_id`, `measurement_date`). The execution plan showed full index scans of approximately 3.24 million snow measurements and 847'798 weather measurements, followed by calendar week filtering.

Only 79'893 snow measurements and 16'247 weather measurements matched the selected week in the final benchmark. Most scanned records were therefore unnecessary for the aggregation.

## 3. Optimization 1: Generated Calendar Week and Indexes

A stored generated column was introduced in both measurement tables to automatically derive the ISO calendar week (1-53) from the measurement date:

```sql
ALTER TABLE SnowMeasurement
ADD COLUMN iso_week TINYINT UNSIGNED
GENERATED ALWAYS AS (WEEK(measurement_date, 3)) STORED;

ALTER TABLE WeatherMeasurement
ADD COLUMN iso_week TINYINT UNSIGNED
GENERATED ALWAYS AS (WEEK(measurement_date, 3)) STORED;
```

Initially, composite indexes on (`iso_week`, `station_id`) and (`iso_week`, `grid_id`) were tested. These were subsequently extended to include all measurement columns required by the weekly aggregations:

```sql
CREATE INDEX idx_snow_week_covering
ON SnowMeasurement (iso_week, station_id, snow_depth_m, fresh_snow_m);

CREATE INDEX idx_weather_week_covering
ON WeatherMeasurement (iso_week, grid_id, temp_avg);
```

## 4. Optimization 2: Covering Index Lookups

Next we reference the generated column directly using:

```sql
WHERE iso_week = @selected_week
```

This avoids referencing `measurement_date` in the filtering expression. In the benchmark, this change enabled MySQL to use covering index lookups instead of table-row lookups on both measurement tables.

The trade-off is additional storage for the generated columns and indexes, as well as index maintenance overhead during data imports and updates.

## 5. Benchmark Methodology

| Configuration      | Week-specific indexes | Filter                                       | Observed access method |
| ------------------ | --------------------- | -------------------------------------------- | ---------------------- |
| Baseline           | Invisible             | `WEEK(measurement_date, 3) = @selected_week` | Full index scan        |
| Indexed expression | Visible               | `WEEK(measurement_date, 3) = @selected_week` | Index lookup           |
| Fully optimized    | Visible               | `iso_week = @selected_week`                  | Covering index lookup  |

These measurements used ISO calendar week 4, skiing level Advanced, priority Powder, all regions and a minimum snow reliability of 20%.

Index visibility was used to simulate the baseline without repeatedly dropping and rebuilding indexes. Invisible indexes remain physically present and maintained, so this benchmark measures query execution performance, not index storage or import overhead.

Execution times were extracted from the root `Limit` operation of `EXPLAIN ANALYZE`. The median is used as the primary comparison metric because it is less sensitive to unusually slow individual runs. All recorded runs are included; no measurements were discarded.

## 6. Benchmark Results

### Individual Execution Times

All times are in milliseconds (ms).

|    Run | Baseline | Indexed expression | Fully optimized |
| -----: | -------: | -----------------: | --------------: |
|      1 |   36'778 |                240 |            40.1 |
|      2 |   35'504 |                153 |            34.8 |
|      3 |   35'309 |                147 |            35.8 |
|      4 |   34'809 |                151 |            40.6 |
|      5 |   35'349 |                160 |            35.9 |
|      6 |   34'990 |                150 |            33.9 |
|      7 |   35'079 |                154 |            36.9 |
|      8 |   35'172 |                152 |            34.5 |
|      9 |   35'379 |                157 |            34.3 |
|     10 |   35'379 |                152 |            36.5 |
| Median |   35'329 |              152.5 |           35.85 |

Adding the week-specific indexes reduced the median execution time from 35.329 seconds to 152.5 milliseconds. Directly referencing the generated column provided a further approximately 4.25 times speedup, reducing the median to 35.85 milliseconds.

### Measurement Rows Accessed

| Operation                        |   Baseline | Indexed expression | Fully optimized |
| -------------------------------- | ---------: | -----------------: | --------------: |
| Snow measurement rows            | ~3'240'000 |             79'893 |          79'893 |
| Weather measurement rows         |    847'798 |             16'247 |          16'247 |
| Total measurement rows           | ~4'087'798 |             96'140 |          96'140 |
| Candidate resorts before `LIMIT` |        317 |                317 |             317 |
| Returned resorts                 |         15 |                 15 |              15 |

The indexed configurations accessed approximately 97.65% fewer measurement rows at the reported scan/lookup operators. The fully optimized configuration further reduced retrieval costs through covering access, rather than reducing the number of matching measurements. The snow-table baseline count is rounded in the execution plan, so the row reduction is approximate.

## 7. Limitations and Validation

- The benchmark covers one set of user parameters and does not establish the same speedup for every calendar week or region.
- Cache state and server load may influence individual measurements. The first run of the indexed expression configuration was noticeably slower than the others, but the cause was not independently verified.
- `EXPLAIN ANALYZE` measures instrumented server-side execution, not end-to-end Metabase dashboard response time.

## 8. Conclusion

The main performance bottleneck was inefficient calendar-week filtering across millions of historical measurement records. Generated ISO week columns and indexes enabled targeted lookups, while explicitly referencing the generated columns enabled covering index access.

Across 10 executions per configuration, the median runtime decreased from **35.329 seconds to 35.85 milliseconds**, corresponding to an approximately **985.5 times speedup** and a **99.90% reduction in execution time**.

The optimized query demonstrates server-side execution performance suitable for interactive use in the Ski Resort Recommender dashboard.

import logging
import time
from datetime import date, datetime, timedelta
from pathlib import Path

import cdsapi
import numpy as np
import pandas as pd
import xarray as xr

BASE_DIR = Path(__file__).resolve().parent
RESORT_FILE = BASE_DIR / 'data'/'ski-resorts.csv'
OUTPUT_DIR = BASE_DIR / 'era5_data' / 'swissskiarea_320_daily_2015_2025'
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

START_DATE = date(2015, 01, 01)
END_DATE = date(2025, 12, 31)
BATCH_DAYS = 7
DELAY_SECONDS = 10
AREA = [48.0, 5.9, 45.7, 10.6]
VARIABLES = [
    '2m_temperature',
    '10m_u_component_of_wind',
    '10m_v_component_of_wind',
    'total_precipitation',
    'snow_depth',
]

resorts = pd.read_csv(RESORT_FILE, dtype={'slug': str})
required = {'slug', 'name', 'lat', 'lon', 'base', 'top'}
if not required.issubset(resorts.columns):
    raise ValueError(f'Missing resort columns: {required - set(resorts.columns)}')
if resorts['slug'].isna().any() or resorts['slug'].duplicated().any():
    raise ValueError('Missing or duplicate resort slugs in resort file')

for col in ('lat', 'lon', 'base', 'top'):
    resorts[col] = pd.to_numeric(resorts[col], errors='raise')
if resorts[['lat', 'lon', 'base', 'top']].isna().any().any():
    raise ValueError('Missing coordinates or elevations')
if not ((resorts['lat'].between(45.7, 48.0)) & (resorts['lon'].between(5.9, 10.6))).all():
    raise ValueError('Some resorts are outside the ERA5 request AREA; expand AREA first')

client = cdsapi.Client()


def build_request(start, end):
    # Request calendar dates for the batch PLUS 00:00 of the next day.
    # CDS year/month/day selectors form a Cartesian product, so request
    # one month at a time (or a single extra day in the next month).
    # We use a list of individual single-day requests at month boundaries
    # to avoid accidentally requesting unwanted dates.
    dates = []
    day = start
    while day <= end + timedelta(days=1):
        dates.append(day)
        day += timedelta(days=1)
    grouped = {}
    for d in dates:
        grouped.setdefault((d.year, d.month), []).append(d.day)
    return grouped


def download_part(year, month, days, target, boundary_only=False):
    if target.exists() and target.stat().st_size > 0:
        return
    if target.exists():
        target.unlink()
    request = {
        'variable': VARIABLES,
        'year': str(year),
        'month': f'{month:02d}',
        'day': [f'{d:02d}' for d in days],
        'time': ['00:00'] if boundary_only else [f'{h:02d}:00' for h in range(24)],
        'data_format': 'netcdf',
        'download_format': 'unarchived',
        'area': AREA,
    }
    client.retrieve('reanalysis-era5-land', request, str(target))


def extract_batch(nc_parts, start, end, csv_file):
    datasets = []
    try:
        for part in nc_parts:
            datasets.append(xr.open_dataset(part))
        # Read each part, concatenate along time, and sort timestamps.
        ds = xr.concat(datasets, dim='valid_time').sortby('valid_time')
        # A batch might include extra hours from its last day; only output
        # dates from start through end.
        rows = []
        for resort in resorts.itertuples(index=False):
            point = ds.sel(latitude=float(resort.lat), longitude=float(resort.lon), method='nearest')
            df = point[['t2m', 'u10', 'v10', 'sde', 'tp']].to_dataframe().reset_index()
            df['valid_time'] = pd.to_datetime(df['valid_time'])
            df['date'] = df['valid_time'].dt.date
            df['temperature_c'] = df['t2m'] - 273.15
            df['wind_kmh'] = np.hypot(df['u10'], df['v10']) * 3.6
            daily = df.groupby('date', as_index=False).agg(
                temperature_c=('temperature_c', 'mean'),
                temperature_min_c=('temperature_c', 'min'),
                temperature_max_c=('temperature_c', 'max'),
                wind_kmh=('wind_kmh', 'mean'),
                wind_max_kmh=('wind_kmh', 'max'),
                snow_depth_m=('sde', 'mean'),
            )
            # ERA5-Land accumulated tp at 00 UTC represents the previous
            # day's total. Shift midnight timestamp back one day.
            midnight = df.loc[df['valid_time'].dt.hour.eq(0), ['valid_time', 'tp']].copy()
            midnight['date'] = (midnight['valid_time'] - pd.Timedelta(days=1)).dt.date
            midnight['precipitation_mm'] = midnight['tp'] * 1000.0
            daily = daily.merge(midnight[['date', 'precipitation_mm']], on='date', how='left')
            daily = daily.loc[(daily['date'] >= start) & (daily['date'] <= end)].copy()
            daily.insert(0, 'resort_id', resort.slug)
            daily.insert(1, 'resort_name', resort.name)
            daily.insert(2, 'resort_lat', resort.lat)
            daily.insert(3, 'resort_lon', resort.lon)
            daily.insert(4, 'resort_base_m', resort.base)
            daily.insert(5, 'resort_top_m', resort.top)
            daily.insert(6, 'era5_grid_lat', float(point.latitude.values))
            daily.insert(7, 'era5_grid_lon', float(point.longitude.values))
            rows.append(daily)
        result = pd.concat(rows, ignore_index=True)
        expected = len(resorts) * ((end - start).days + 1)
        if len(result) != expected:
            raise ValueError(f'Expected {expected} rows, got {len(result)}')
        if result['precipitation_mm'].isna().any():
            raise ValueError('Missing precipitation values; batch not saved')
        temp_file = csv_file.with_suffix('.tmp')
        result.to_csv(temp_file, index=False)
        temp_file.replace(csv_file)
        print(f'Saved {csv_file.name}: {len(result):,} rows', flush=True)
    finally:
        for ds in datasets:
            ds.close()


def _valid_csv(path, start, end):
    expected = len(resorts) * ((end - start).days + 1)
    try:
        df = pd.read_csv(path, usecols=['resort_id', 'date', 'precipitation_mm', 'resort_base_m', 'resort_top_m', 'era5_grid_lat', 'era5_grid_lon'])
        return (len(df) == expected and df['precipitation_mm'].notna().all()
                and df['resort_id'].nunique() == len(resorts)
                and df['date'].min() == start.isoformat()
                and df['date'].max() == end.isoformat())
    except (ValueError, OSError, KeyError):
        return False


def main():
    cursor = START_DATE
    while cursor <= END_DATE:
        end = min(cursor + timedelta(days=BATCH_DAYS - 1), END_DATE)
        label = f'{cursor:%Y%m%d}_{end:%Y%m%d}'
        csv_file = OUTPUT_DIR / f'weather_{label}.csv'
        if csv_file.exists() and csv_file.stat().st_size > 0 and _valid_csv(csv_file, cursor, end):
            print(f'Skipping completed {label}', flush=True)
            cursor = end + timedelta(days=1)
            continue
        print(f'Processing {cursor} to {end}', flush=True)
        groups = build_request(cursor, end)
        nc_parts = []
        try:
            for (year, month), days in sorted(groups.items()):
                # For the final next-day boundary, only midnight is needed.
                boundary_only = (len(days) == 1 and date(year, month, days[0]) == end + timedelta(days=1))
                part_file = OUTPUT_DIR / f'raw_{label}_{year}{month:02d}.nc'
                download_part(year, month, days, part_file, boundary_only)
                nc_parts.append(part_file)
            extract_batch(nc_parts, cursor, end, csv_file)
            for part in nc_parts:
                part.unlink(missing_ok=True)
        except Exception as exc:
            print(f'Stopped at {label}: {exc}', flush=True)
            print('Previously saved CSV files are safe. Restart later to resume.', flush=True)
            return
        cursor = end + timedelta(days=1)
        time.sleep(DELAY_SECONDS)
    print('All daily batches completed!', flush=True)


if __name__ == '__main__':
    main()

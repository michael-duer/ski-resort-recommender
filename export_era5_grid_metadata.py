"""Export one ERA5-Land grid-matching metadata row per SwissSkiArea resort.
Run after at least one batch of ERA5_swissskiarea_320_solar.py has completed.
No CDS request is needed. Grid elevation is deliberately left blank until independently retrieved.
"""
from pathlib import Path
import numpy as np
import pandas as pd

BASE = Path(__file__).resolve().parent
RESORTS = BASE / 'ski-resorts.csv'
BATCHES = BASE / 'era5_data' / 'swissskiarea_320_daily_solar_2015_2025'
OUT = BASE / 'era5_grid_metadata_320.csv'

files = sorted(BATCHES.glob('weather_*.csv'))
if not files:
    raise SystemExit(f'No completed weather batches in {BATCHES}. Finish at least one batch first.')

resorts = pd.read_csv(RESORTS, dtype={'slug': str})
if resorts['slug'].duplicated().any():
    raise ValueError('Duplicate resort slugs')

sample = pd.read_csv(files[0], usecols=[
    'resort_id', 'era5_grid_lat', 'era5_grid_lon'
])
points = sample.drop_duplicates()
if points['resort_id'].duplicated().any():
    raise ValueError('Some resorts have multiple grid points in first batch')

meta = resorts[['slug', 'name', 'canton', 'municipality', 'lat', 'lon', 'base', 'top']].rename(columns={
    'slug': 'resort_id', 'name': 'resort_name',
    'lat': 'resort_lat', 'lon': 'resort_lon',
'base': 'resort_base_m', 'top': 'resort_top_m'
})
meta = meta.merge(points, on='resort_id', how='left', validate='one_to_one')
if meta[['era5_grid_lat', 'era5_grid_lon']].isna().any().any():
    raise ValueError('Some resorts have no grid point in the saved batch')

# Haversine great-circle distance (kilometres).
lat1, lon1, lat2, lon2 = map(np.radians, (
    meta['resort_lat'].to_numpy(), meta['resort_lon'].to_numpy(),
    meta['era5_grid_lat'].to_numpy(), meta['era5_grid_lon'].to_numpy()
))
a = np.sin((lat2-lat1)/2)**2 + np.cos(lat1)*np.cos(lat2)*np.sin((lon2-lon1)/2)**2
meta['distance_km'] = 6371.0088 * 2 * np.arcsin(np.sqrt(np.clip(a, 0, 1)))
meta['grid_elevation_m'] = np.nan  # Requires a separate ERA5-Land geopotential (z) field.
meta['elevation_difference_from_base_m'] = np.nan
meta['data_source'] = 'Copernicus ERA5-Land'
meta['matching_method'] = 'nearest latitude/longitude grid point'
meta['daily_time_basis'] = 'UTC'
meta['source_weather_batch'] = files[0].name
meta.to_csv(OUT, index=False)
print(f'Exported {len(meta)} resorts to {OUT}')
print(f'Grid-point distance: median {meta.distance_km.median():.2f} km, maximum {meta.distance_km.max():.2f} km')
print('Grid elevation and elevation difference are blank until the geopotential field is retrieved.')

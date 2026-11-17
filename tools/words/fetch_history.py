#!/usr/bin/env python3
"""Fetch one real year of hourly weather per region from Open-Meteo's free archive.

Writes tools/words/data/<region>.json in the shape the Swift harness reads.
Usage: python3 -I tools/words/fetch_history.py [--start 2025-11-01] [--end 2026-10-31]
"""
import argparse
import json
import pathlib
import urllib.parse
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent

# One representative point per microclimate region.
REGIONS = [
    {"id": "manhattan", "name": "Manhattan (Midtown)", "lat": 40.7580, "lon": -73.9855, "tz": "America/New_York"},
    {"id": "nyc", "name": "Greater NYC (Brooklyn)", "lat": 40.6782, "lon": -73.9442, "tz": "America/New_York"},
    {"id": "lajolla", "name": "La Jolla", "lat": 32.8450, "lon": -117.2650, "tz": "America/Los_Angeles"},
    {"id": "sandiego", "name": "Greater San Diego (Mission Valley)", "lat": 32.7678, "lon": -117.1500, "tz": "America/Los_Angeles"},
    {"id": "sf", "name": "San Francisco", "lat": 37.7620, "lon": -122.4400, "tz": "America/Los_Angeles"},
    {"id": "bayarea", "name": "Peninsula / South Bay (Sunnyvale)", "lat": 37.3688, "lon": -122.0363, "tz": "America/Los_Angeles"},
    {"id": "phoenix", "name": "Phoenix (Midtown)", "lat": 33.4484, "lon": -112.0740, "tz": "America/Phoenix"},
    {"id": "chennai", "name": "Chennai (Mylapore)", "lat": 13.0368, "lon": 80.2676, "tz": "Asia/Kolkata"},
]

FIELDS = ["temperature_2m", "relative_humidity_2m", "wind_speed_10m", "wind_gusts_10m",
          "wind_direction_10m", "cloud_cover", "precipitation", "snowfall", "weather_code"]


def fetch(region, start, end):
    q = urllib.parse.urlencode({
        "latitude": region["lat"], "longitude": region["lon"],
        "start_date": start, "end_date": end,
        "hourly": ",".join(FIELDS),
        "wind_speed_unit": "ms", "timezone": "GMT", "timeformat": "unixtime",
    })
    with urllib.request.urlopen(f"https://archive-api.open-meteo.com/v1/archive?{q}", timeout=120) as r:
        h = json.loads(r.read())["hourly"]
    hours = []
    for i, t in enumerate(h["time"]):
        vals = [h[f][i] for f in FIELDS]
        if any(v is None for v in vals[:2]):
            continue
        hours.append({
            "t": t,
            "airC": h["temperature_2m"][i],
            "rh": h["relative_humidity_2m"][i] / 100,
            "windMS": h["wind_speed_10m"][i] or 0,
            "gustMS": h["wind_gusts_10m"][i] or 0,
            "dir": h["wind_direction_10m"][i],
            "cloud": (h["cloud_cover"][i] or 0) / 100,
            "precipMM": h["precipitation"][i] or 0,
            "snowCM": h["snowfall"][i] or 0,
            "code": h["weather_code"][i] or 0,
        })
    return {**region, "hours": hours}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--start", default="2025-11-01")
    p.add_argument("--end", default="2026-10-31")
    a = p.parse_args()
    (HERE / "data").mkdir(exist_ok=True)
    for r in REGIONS:
        data = fetch(r, a.start, a.end)
        (HERE / "data" / f"{r['id']}.json").write_text(json.dumps(data))
        print(f"{r['id']:10} {len(data['hours'])} hours")


if __name__ == "__main__":
    main()

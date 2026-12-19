#!/usr/bin/env python3
"""Refresh a private cache from a user timer, or display it without network I/O."""
import argparse
import json
import math
import os
from pathlib import Path
import sys
import tempfile
import time
from http.client import HTTPException
from urllib.parse import urlencode
from urllib.request import Request, urlopen

CACHE = Path.home() / ".cache/hyprlock/weather"
LOCATION = Path.home() / ".config/hypr-weather/location"
ERRORS = (OSError, HTTPException, ValueError, KeyError, TypeError, OverflowError)
FIELDS = ("weather_code", "is_day", "temperature_2m", "apparent_temperature",
          "wind_speed_10m", "relative_humidity_2m", "visibility")


def request(url):
    req = Request(url, headers={"Accept": "application/json", "User-Agent": "HyprlockWeather/1.0"})
    with urlopen(req, timeout=6) as response:
        return json.loads(response.read(65536))


def location():
    try:
        pair = LOCATION.read_text(encoding="utf-8")
    except FileNotFoundError:
        pair = request("https://ipinfo.io/json")["loc"]
    if not isinstance(pair, str):
        raise ValueError("Missing location")
    lat, lon = map(float, pair.strip().split(","))
    if not (-90 <= lat <= 90 and -180 <= lon <= 180):
        raise ValueError("Invalid location")
    return {"latitude": round(lat, 2), "longitude": round(lon, 2)}


def condition(code, day):
    if code in (0, 1):
        return "󰖙  Clear" if day else "󰖔  Clear"
    if code == 2:
        return "  Partly cloudy" if day else "  Partly cloudy"
    if code == 3:
        return "  Overcast"
    if code in (45, 48):
        return "  Fog"
    if code in (56, 57, 66, 67):
        return "  Freezing rain"
    if code in (51, 53, 55):
        return "  Drizzle"
    if code in (61, 63, 65, 80, 81, 82):
        return "  Rain" if day else "  Rain"
    if code in (71, 73, 75, 77, 85, 86):
        return "  Snow"
    if code in (95, 96, 99):
        return "  Thunderstorms"
    return "  Weather"


def number(data, key):
    value = data[key]
    if type(value) not in (float, int) or not math.isfinite(value):
        raise ValueError("Invalid weather data")
    return value


def forecast():
    coords = location()
    query = urlencode(dict(coords, current=",".join(FIELDS),
                           temperature_unit="fahrenheit", wind_speed_unit="mph"))
    current = request("https://api.open-meteo.com/v1/forecast?" + query)["current"]
    code, day, temp, feels, wind, humidity, visibility = (number(current, k) for k in FIELDS)
    try:
        query = urlencode(dict(coords, current="us_aqi"))
        air = request("https://air-quality-api.open-meteo.com/v1/air-quality?" + query)
        aqi = f"  AQI {number(air['current'], 'us_aqi'):.0f}"
    except ERRORS:
        aqi = ""  # Air quality may be unavailable even when the forecast is fine.
    return (f"{condition(code, day)}\n"
            f"  {temp:.0f}°F (Feels like {feels:.0f}°F)\n"
            f"  {wind:.0f} mph\n"
            f"  {humidity:.0f}%\n"
            f"  {visibility / 1609.344:.1f} mi{aqi}")


def refresh():
    text = forecast()
    CACHE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CACHE.parent, encoding="utf-8",
                                     delete=False) as tmp:
        try:
            tmp.write(text)
            tmp.flush()
            os.replace(tmp.name, CACHE)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def display():
    try:
        with CACHE.open(encoding="utf-8") as saved:
            age = time.time() - os.fstat(saved.fileno()).st_mtime
            text = saved.read()
    except (OSError, UnicodeError):
        return "Weather unavailable"
    if age > 6 * 3600 or age < -60:
        return "Weather unavailable"
    if age > 30 * 60:
        text = text.replace("\n", " (cached)\n", 1)
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true", help="fetch and save new conditions")
    if parser.parse_args().refresh:
        try:
            refresh()
        except ERRORS as exc:
            print(f"Weather refresh failed ({type(exc).__name__}). "
                  "Check network and location. Previous cache preserved.", file=sys.stderr)
            return 1
    else:
        print(display())
    return 0


if __name__ == "__main__":
    sys.exit(main())

import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import time
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "config/hypr/scripts"))
import weather


class WeatherTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        home = Path(temp.name)
        self.cache = home / ".cache/hyprlock/weather"
        self.location = home / ".config/hypr-weather/location"
        self.urls = []

        def request(url):
            self.urls.append(url)
            host = urlsplit(url).hostname
            if host == "ipinfo.io":
                return {"loc": "12.345,67.890"}
            if host == "air-quality-api.open-meteo.com":
                return {"current": {"us_aqi": 42}}
            self.assertEqual(host, "api.open-meteo.com")
            return {"current": dict(zip(weather.FIELDS, [2, 1, 51.9, 50.0, 9, 42, 16093.44]))}

        for obj in (patch.object(weather, "CACHE", self.cache),
                    patch.object(weather, "LOCATION", self.location),
                    patch.object(weather, "request", request)):
            obj.start()
            self.addCleanup(obj.stop)

    def test_refresh_and_render_without_network(self):
        weather.refresh()
        self.assertEqual(len(self.urls), 3)
        query = parse_qs(urlsplit(self.urls[1]).query)
        self.assertEqual(query["temperature_unit"], ["fahrenheit"])
        self.assertEqual(query["wind_speed_unit"], ["mph"])
        text = weather.display()
        for phrase in ("Partly cloudy", "52°F", "Feels like 50°F", "9 mph",
                       "42%", "10.0 mi", "AQI 42"):
            self.assertIn(phrase, text)
        self.assertEqual(len(text.splitlines()), 5)
        self.assertEqual(len(self.urls), 3)
        self.assertEqual(self.cache.stat().st_mode & 0o777, 0o600)

    def test_local_coordinates_skip_geoip(self):
        self.location.parent.mkdir(parents=True)
        self.location.write_text("1.23,-4.56\n")
        weather.refresh()
        self.assertEqual(len(self.urls), 2)
        self.assertIn("longitude=-4.56", self.urls[0])
        self.location.write_text("91,0")
        with self.assertRaises(ValueError):
            weather.refresh()
        self.assertEqual(len(self.urls), 2)

    def test_bad_or_missing_data_never_clobbers_cache(self):
        self.assertEqual(weather.display(), "Weather unavailable")
        weather.refresh()
        before = self.cache.read_bytes()
        for error in (TimeoutError(), {"loc": "nan,0"}, {}, {"loc": []}):
            with patch.object(weather, "request", side_effect=[error]):
                with self.assertRaises(weather.ERRORS):
                    weather.refresh()
            self.assertEqual(self.cache.read_bytes(), before)
        for age, label in [(1900, "(cached)"), (22000, "Weather unavailable")]:
            t = time.time() - age
            os.utime(self.cache, (t, t))
            self.assertIn(label, weather.display())

    def test_air_quality_outage_is_nonfatal(self):
        real = weather.request
        with patch.object(weather, "request", side_effect=[
                {"loc": "10,11"}, real("https://api.open-meteo.com"), TimeoutError()]):
            weather.refresh()
        self.assertIn("52°F", weather.display())
        self.assertNotIn("AQI", weather.display())

    def test_lock_label_and_timer_are_connected(self):
        units = ROOT / "systemd/user"
        service = (units / "hyprlock-weather.service").read_text()
        timer = (units / "hyprlock-weather.timer").read_text()
        self.assertIn('"%h/.config/hypr/scripts/weather.py" --refresh', service)
        self.assertIn("OnUnitActiveSec=15min", timer)
        lock = (ROOT / "config/hypr/hyprlock.conf").read_text()
        cmd = next(s.split("] ", 1)[1] for s in lock.splitlines() if "weather.py" in s)
        self.assertNotIn("--refresh", cmd)
        home = self.cache.parents[2]
        (home / ".config").symlink_to(ROOT / "config")
        weather.refresh()
        result = subprocess.check_output(["sh", "-c", cmd], text=True,
                                         env=dict(os.environ, HOME=str(home)), timeout=3)
        self.assertEqual(result.strip(), self.cache.read_text())


if __name__ == "__main__":
    unittest.main()

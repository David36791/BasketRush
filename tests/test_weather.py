"""Replay Open-Meteo-shaped fixtures against an isolated SCO container."""
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import subprocess
import unittest
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "basketrush-weather-test"
BASE = os.environ.get("BASKETRUSH_TEST_URL", "http://127.0.0.1:52776/api/v1")


class WeatherTest(unittest.TestCase):
    def setUp(self):
        self.assertEqual(os.environ.get("COMPOSE_PROJECT_NAME"), PROJECT)
        volume = subprocess.check_output(
            ["docker", "compose", "config", "--format", "json"], cwd=ROOT, text=True,
        )
        config = json.loads(volume)
        mounts = config["services"]["sco"]["volumes"]
        self.assertEqual(next(m["source"] for m in mounts if m["target"] == "/external"),
                         str(ROOT / ".local" / "weather-test"))
        self.time = datetime.now(timezone.utc).replace(second=0, microsecond=0)

    def read(self):
        with urlopen(f"{BASE}/weather", timeout=10) as response:
            return json.load(response)

    def iris(self, command):
        result = subprocess.run(
            ["docker", "compose", "exec", "-T", "sco", "iris", "session", "IRIS", "-U", "SC"],
            cwd=ROOT, input=command + "halt\n", text=True, capture_output=True, check=True,
        )
        return result.stdout

    def ingest(self, minutes, humidity, expect=True):
        observed = (self.time + timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%M")
        payload = json.dumps({"utc_offset_seconds": 0, "current": {
            "time": observed, "relative_humidity_2m": humidity,
        }}, separators=(",", ":")).replace('"', '""')
        command = (
            f'set sc=##class(BasketRush.Weather).Ingest("{payload}",80,75)\n'
            'write "INGEST:",$system.Status.IsOK(sc),!\n'
            'if $system.Status.IsError(sc) { do $system.Status.DisplayError(sc) }\n'
        )
        output = self.iris(command)
        self.assertIn(f"INGEST:{int(expect)}", output.splitlines(), output)

    def test_alert_lifecycle_and_duplicates(self):
        self.assertEqual(self.read()["freshness"], "unavailable")
        self.ingest(-7, 79)
        self.assertIsNone(self.read()["issue"])
        self.ingest(-6, 80)
        first = self.read()["issue"]
        self.assertEqual(first["status"], "open")
        self.assertEqual(first["observation"]["relativeHumidity"], 80)
        self.ingest(-6, 95)
        self.assertEqual(self.read()["humidity"], 80)
        self.ingest(-5, 88)
        self.assertEqual(self.read()["issue"]["id"], first["id"])
        self.ingest(-4, 75)
        self.assertEqual(self.read()["issue"]["status"], "open")
        self.ingest(-3, 74)
        self.assertEqual(self.read()["issue"]["status"], "closed")
        self.ingest(-2, 81)
        new = self.read()["issue"]
        self.assertEqual(new["status"], "open")
        self.assertNotEqual(new["id"], first["id"])
        self.ingest(-10, 93)
        self.ingest(-1, 105, expect=False)
        self.ingest(-130, 90, expect=False)
        self.assertEqual(self.read()["humidity"], 81)
        self.assertEqual(self.read()["issue"]["id"], new["id"])
        old = (self.time - timedelta(hours=3)).strftime("%Y-%m-%dT%H:%M")
        command = (
            'set result=##class(%SQL.Statement).%ExecDirect(,'
            '"UPDATE BasketRush.WeatherReading SET ObservedAt = ? WHERE LocationId = ?",'
            f'"{old}","LOC-WARE-001")\n'
            'write "UPDATED:",result.%ROWCOUNT,!\n'
        )
        output = self.iris(command)
        self.assertIn("UPDATED:1", output.splitlines(), output)
        aged = self.read()
        self.assertEqual(aged["freshness"], "stale")
        self.assertEqual(aged["issue"]["id"], new["id"])
        self.assertEqual(aged["issue"]["status"], "open")


if __name__ == "__main__":
    unittest.main(verbosity=2)

#!/usr/bin/env python3
"""Prints the UDID of the best available iPhone simulator on the newest iOS runtime."""
import json, re, subprocess, sys

data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
best = None
for runtime, devices in data["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        name = d["name"]
        if not name.startswith("iPhone"):
            continue
        rank = 0
        if "Pro" in name and "Max" not in name:
            rank = 3
        elif re.fullmatch(r"iPhone \d+", name):
            rank = 2
        elif "Max" in name or "Plus" in name:
            rank = 1
        num = int((re.search(r"iPhone (\d+)", name) or re.search(r"(\d+)", "0")).group(1))
        key = (version, num, rank)
        if best is None or key > best[0]:
            best = (key, d["udid"], name, runtime)
if not best:
    sys.exit("no iPhone simulator found")
print(f"{best[2]} on {best[3]}", file=sys.stderr)
print(best[1])

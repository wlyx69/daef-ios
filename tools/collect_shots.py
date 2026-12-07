#!/usr/bin/env python3
"""Renames exported xcresult attachments to their readable names: collect_shots.py <export dir> <out dir>."""
import json, pathlib, re, shutil, sys

src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
manifest = json.loads((src / "manifest.json").read_text())
count = 0
for test in manifest:
    for att in test.get("attachments", []):
        exported = src / att["exportedFileName"]
        human = att.get("suggestedHumanReadableName") or att["exportedFileName"]
        # "ar-light-03-home_0_UUID.png" -> "ar-light-03-home.png"
        stem, ext = (human.rsplit(".", 1) + [""])[:2]
        stem = re.sub(r"_\d+_[0-9A-Fa-f-]{36}$", "", stem)
        target = out / (stem + ("." + ext if ext else ""))
        if exported.exists():
            shutil.copyfile(exported, target)
            count += 1
print(f"{count} attachments")

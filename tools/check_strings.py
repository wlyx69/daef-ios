#!/usr/bin/env python3
"""Checks the .strings files: syntax, same keys in ar/en, same %@ count, and every key used in Swift exists."""
import re, sys, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
line_re = re.compile(r'^"((?:[^"\\]|\\.)+)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$')

def parse(path):
    out, bad = {}, []
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("/*") or s.startswith("//"):
            continue
        m = line_re.match(s)
        if not m:
            bad.append((n, s))
            continue
        k, v = m.group(1), m.group(2)
        if k in out:
            bad.append((n, f"duplicate key {k}"))
        out[k] = v
    return out, bad

errors = 0
tables = {}
for lang in ("ar", "en"):
    for name in ("Localizable", "InfoPlist"):
        p = root / f"App/Resources/{lang}.lproj/{name}.strings"
        t, bad = parse(p)
        tables[(lang, name)] = t
        for n, s in bad:
            print(f"SYNTAX {p.name} {lang}:{n}: {s}"); errors += 1

for name in ("Localizable", "InfoPlist"):
    a, e = tables[("ar", name)], tables[("en", name)]
    for k in sorted(set(a) ^ set(e)):
        print(f"MISSING in {'en' if k in a else 'ar'} {name}: {k}"); errors += 1
    for k in set(a) & set(e):
        if a[k].count("%@") != e[k].count("%@"):
            print(f"PLACEHOLDER mismatch {k}: ar={a[k].count('%@')} en={e[k].count('%@')}"); errors += 1

# keys used in Swift: L("key" ...) and L(someKey) literals inside quotes
used = set()
swift = list((root / "App/Sources").rglob("*.swift"))
for f in swift:
    src = f.read_text(encoding="utf-8")
    for m in re.finditer(r'\bL\("([a-zA-Z0-9_.]+)"', src):
        used.add(m.group(1))
    for m in re.finditer(r'return "((?:permission|appearance|review|settings)\.[a-zA-Z0-9_.]+)"', src):
        used.add(m.group(1))
    for m in re.finditer(r'L\([^)]*\? "([a-z0-9_.]+)" : "([a-z0-9_.]+)"', src):
        used.add(m.group(1)); used.add(m.group(2))
    # Shortcuts titles and labels are LocalizedStringResource keys, not L(...) calls
    for m in re.finditer(r'"(intent\.[a-zA-Z0-9_.]+)"', src):
        used.add(m.group(1))
    for m in re.finditer(r'(?:acceptLabel|denyLabel): "([a-zA-Z0-9_.]+)"', src):
        used.add(m.group(1))
# dynamic keys
used |= {f"privacy.point{i}" for i in range(1, 5)}
used |= {f"appearance.{x}" for x in ("system", "light", "dark")}
loc = tables[("ar", "Localizable")]
for k in sorted(used):
    if k.startswith(("review.cell.", "review.heart.", "review.segment.")) and k.count(".") >= 2 and k not in loc and not re.search(r'[a-z]$', k):
        continue
    if k not in loc and not k.startswith(("review.cell.\\", "review.heart.\\")):
        # identifiers such as review.segment.delete are accessibility ids, not strings
        ids = {"review.segment.delete", "review.segment.keep", "review.empty", "settings.hidden", "settings.faceid",
               "settings.appearance", "settings.language", "settings.how", "settings.contact", "settings.rate",
               "settings.share", "settings.privacy", "settings.history", "settings.version"}
        if k in ids:
            continue
        print(f"UNDEFINED key used in Swift: {k}"); errors += 1

unused = sorted(set(loc) - used)
print(f"keys: {len(loc)} defined, {len(used)} referenced, unused: {unused}")
print("OK" if errors == 0 else f"{errors} problem(s)")
sys.exit(1 if errors else 0)

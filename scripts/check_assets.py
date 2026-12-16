#!/usr/bin/env python3
"""Static check: every icon / illustration / Lottie name referenced in app/lib exists in app/assets.
Run: python3 scripts/check_assets.py   (exit code 1 on any missing asset)."""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, "app", "lib")
A = os.path.join(ROOT, "app", "assets")


def names(folder, ext):
    return {f[: -len(ext)] for f in os.listdir(os.path.join(A, folder)) if f.endswith(ext)}


icons = names("icons", ".svg")
illus = names("illustrations", ".svg")
brand = names("branding", ".svg")
lottie = names("lottie", ".json")

PATTERNS = [
    (re.compile(r"AppIcon\(\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"CcIconButton\(\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"\bicon:\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"\b(?:trailingIcon):\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"StatusChip\([^)]*icon:\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"_Meta\(\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"_Quick\('[^']*',\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"_Feature\(icon:\s*'([A-Za-z]+)'"), icons, "icon"),
    (re.compile(r"Illustration\(\s*'([A-Za-z]+)'(?![^)]*folder:)"), illus, "illustration"),
    (re.compile(r"Illustration\(\s*'([A-Za-z]+)'[^)]*folder:\s*'branding'"), brand, "brand mark"),
    (re.compile(r"\billustration:\s*'([A-Za-z]+)'"), illus, "illustration"),
    (re.compile(r"\billus\b[^;]*?'([A-Za-z]+)'"), set(), None),
    (re.compile(r"AppLottie\(\s*'([a-z-]+)'"), lottie, "lottie"),
    (re.compile(r"\blottie:\s*'([a-z-]+)'"), lottie, "lottie"),
]

# Tuples like ('letter', 'Waiting…', …) in switch expressions: first element is an illustration.
TUPLE_ILLUS = re.compile(r"=> \('([A-Za-z]+)', (?:'|t\.sent|\")")
# Icon tables: ('Home', 'home') navigation tabs; ('wifiOff', AppColors...) banners; icon switch arms.
TUPLE_ICON = [re.compile(r"\('[A-Z][A-Za-z ]+', '([a-z][A-Za-z]+)'\)"), re.compile(r"=> \('([a-z][A-Za-z]+)', AppColors\."),
              re.compile(r"=> '([a-z][A-Za-z]+)',\s*$", re.M)]

missing = []
count = 0
for dirpath, _, files in os.walk(LIB):
    for f in files:
        if not f.endswith(".dart"):
            continue
        path = os.path.join(dirpath, f)
        src = open(path, encoding="utf-8").read()
        rel = os.path.relpath(path, ROOT)
        for rx, pool, kind in PATTERNS:
            if kind is None:
                continue
            for m in rx.finditer(src):
                count += 1
                if m.group(1) not in pool:
                    missing.append(f"{rel}: {kind} '{m.group(1)}'")
        for m in TUPLE_ILLUS.finditer(src):
            count += 1
            if m.group(1) not in illus:
                missing.append(f"{rel}: illustration '{m.group(1)}' (switch tuple)")
        for rx in TUPLE_ICON:
            for m in rx.finditer(src):
                count += 1
                n = m.group(1)
                if n not in icons and n not in {"pending", "sent", "failed", "skipped", "photo", "video", "voice", "text"}:
                    missing.append(f"{rel}: icon '{n}' (table)")

print(f"checked {count} asset references")
for m in sorted(set(missing)):
    print("MISSING", m)
sys.exit(1 if missing else 0)

#!/usr/bin/env python3
"""Builds engine/data/*.tsv from a checkout of the upstream data files.

    tools/extract_data.py path/to/upstream

The upstream files (database.db3, autodict.plist, regex.json, data.json and
data/extra-words.tsv) are covered by the Mozilla Public License 1.1; see NOTICE.md.
"""
import json
import os
import plistlib
import sqlite3
import sys

src = sys.argv[1]
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "engine", "data")
os.makedirs(out, exist_ok=True)


def write(name, rows):
    with open(os.path.join(out, name), "w", encoding="utf-8", newline="\n") as f:
        for row in rows:
            assert all("\t" not in c and "\n" not in c for c in row), row
            f.write("\t".join(row) + "\n")
    print(f"{name}: {len(rows)} rows")


words = {}
db = sqlite3.connect(os.path.join(src, "database.db3"))
tables = [t for (t,) in db.execute("select name from sqlite_master where type='table'")]
for t in sorted(tables):
    if t in ("Suffix", "sqlite_sequence"):
        continue
    for (w,) in db.execute(f'select Words from "{t}"'):
        if w:
            words.setdefault(w, set()).add(t.lower())
with open(os.path.join(src, "data", "extra-words.tsv"), encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if line and not line.startswith("#") and "\t" in line:
            t, w = (x.strip() for x in line.split("\t", 1))
            words.setdefault(w, set()).add(t.lower())
write("words.tsv", [(w, ",".join(sorted(ts))) for w, ts in sorted(words.items())])

write("suffixes.tsv", sorted({r: b for r, b in db.execute("select English, Bangla from Suffix")}.items()))

with open(os.path.join(src, "autodict.plist"), "rb") as f:
    write("autocorrect.tsv", sorted(plistlib.load(f).items()))

with open(os.path.join(src, "regex.json"), encoding="utf-8") as f:
    patterns = {}
    for p in json.load(f)["patterns"]:
        initial = ""
        for r in p["rules"]:
            (m,) = r["matches"]
            assert (m["type"], m["scope"], m["value"]) == ("prefix", "punctuation", "")
            initial = r["replace"]
        patterns[p["find"]] = (p["replace"], initial)
write("patterns.tsv", [(k, *v) for k, v in sorted(patterns.items())])

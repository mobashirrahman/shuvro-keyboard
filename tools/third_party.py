#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Writes LICENSES/third-party.txt from the libraries compiled into the engine."""
import json
import os
import subprocess

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
meta = json.loads(subprocess.check_output(
    ["cargo", "metadata", "--format-version", "1", "--locked", "--filter-platform", "aarch64-apple-darwin"], cwd=root))
packages = {p["id"]: p for p in meta["packages"]}
nodes = {n["id"]: n for n in meta["resolve"]["nodes"]}
(start,) = meta["workspace_members"]
seen, queue = set(), [start]
while queue:
    node = queue.pop()
    if node in seen:
        continue
    seen.add(node)
    for dep in nodes[node]["deps"]:
        macro = any("proc-macro" in t["kind"] for t in packages[dep["pkg"]]["targets"])
        if not macro and any(k["kind"] is None for k in dep["dep_kinds"]):
            queue.append(dep["pkg"])
seen.discard(start)

with open(os.path.join(root, "LICENSES", "third-party.txt"), "w", encoding="utf-8") as out:
    for p in sorted((packages[i] for i in seen), key=lambda p: p["name"]):
        folder = os.path.dirname(p["manifest_path"])
        names = sorted(n for n in os.listdir(folder) if n.upper().startswith(("LICENSE", "COPYING")))
        pick = [n for n in names if "MIT" in n.upper()] or names
        assert pick, f"{p['name']} has no licence file"
        with open(os.path.join(folder, pick[0]), encoding="utf-8") as f:
            text = f.read().strip()
        out.write(f"{p['name']} {p['version']} ({p['license']})\n{p['repository']}\n\n{text}\n\n{'-' * 72}\n\n")
        print(p["name"], p["version"], p["license"], pick[0])

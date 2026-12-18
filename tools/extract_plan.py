#!/usr/bin/env python3
"""Extracts the plan JSON from the spec markdown and validates it.
Usage: extract_plan.py <spec.md> <out Plan.json>"""
import json, sys, re
src, out = sys.argv[1], sys.argv[2]
t = open(src, encoding="utf-8").read()
m = re.search(r"^PLAN_JSON_BEGIN\s*\n```json\n(.*?)\n```\s*\nPLAN_JSON_END", t, re.S | re.M)
if not m: sys.exit("plan block not found")
d = json.loads(m.group(1))
days = d["days"]; assert len(days) == 30
ids = [t["id"] for x in days for t in x["tasks"]]
assert len(ids) == 114 == len(set(ids)), (len(ids), len(set(ids)))
tot = sum(x["minutes"] for x in days); assert tot == 3540, tot
for x in days:
    assert sum(t["minutes"] for t in x["tasks"]) == x["minutes"], x["day"]
    assert 1 <= x["week"] <= len(d["groups"])
open(out, "w", encoding="utf-8").write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")
print("OK", len(days), "days", len(ids), "tasks", tot, "min")

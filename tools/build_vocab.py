#!/usr/bin/env python3
"""يبني App/Resources/Vocabulary.json من tools/vocab_src/*.txt ويتحقق من كل شرط:
30 قائمة، 10 كلمات لكل قائمة، تطابق تام مع القائمة المعتمدة، كل الحقول معبأة،
وجود الكلمة داخل مثالها (لسؤال الفراغ)، وأسئلة اختيار من متعدد بلا لبس."""
import json, re, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "vocab_src")
OUT = os.path.join(HERE, "..", "App", "Resources", "Vocabulary.json")

# مجموعات متقاربة المعنى: لا تُستخدم معًا كخيارات في السؤال نفسه
CLUSTERS = [
 {"consequently","as a result","it follows that","lead to"},
 {"in contrast","by contrast","whereas"},
 {"significant","considerable","substantial"},
 {"tackle","address","mitigate"},
 {"enforce","impose","prohibit","regulate"},
 {"rise","surge"}, {"decline","plunge"}, {"steady","gradual"},
 {"analyse","investigate"}, {"reliable","valid"},
 {"misleading","misinformation"}, {"heritage","tradition"}, {"preserve","conserve","maintain"},
 {"challenging","demanding"}, {"indicate","demonstrate"}, {"crucial","fundamental"},
 {"energy-efficient","fuel-efficient","efficiency"}, {"enhance","facilitate"},
 {"assumption","hypothesis"}, {"legislation","regulation"}, {"evidence","findings"},
 {"unemployment","workload"}, {"scholarship","tuition fees"},
 {"authorities","public services"}, {"punishment","deterrent"},
 {"inequality","poverty"}, {"cancellation","refund"}, {"registration","membership","reservation"},
 {"investment","revenue","profit"}, {"influence","coverage","audience"},
 {"stem from","contribute to","lead to"},
]
ALLOWED = {  # أنواع الكلمات المسموح بها كمشتّتات في سؤال الفراغ حسب نوع الهدف
 "noun": ["verb","adverb"], "adjective": ["verb","adverb"],
 "verb": ["noun","adjective","adverb"], "adverb": ["noun","verb","adjective"],
 "phrase": ["noun","verb","adjective"], "preposition": ["noun","verb","adjective","adverb"],
 "conjunction": ["noun","verb","adjective"],
}

def group(pos):
    first = pos.split("/")[0].strip().split()[0]
    return {"passive": "verb", "phrasal": "verb"}.get(first, first)

def cluster_of(en):
    return next((c for c in CLUSTERS if en in c), {en})

def contains(sentence, en):
    return re.search(r"(?<![A-Za-z])" + re.escape(en) + r"(?![A-Za-z])", sentence, re.I)

days = []
cur = None
for fn in ["days_01_10.txt", "days_11_20.txt", "days_21_30.txt"]:
    for ln in open(os.path.join(SRC, fn), encoding="utf-8"):
        ln = ln.rstrip("\n")
        if not ln.strip(): continue
        if ln.startswith("##"):
            n, theme, ar = ln[2:].strip().split("|")
            cur = {"day": int(n), "theme": theme, "themeAr": ar, "words": [], "quiz": []}
            days.append(cur); continue
        f = ln.split("|")
        if len(f) != 6: sys.exit(f"سطر غير صالح (عدد الحقول {len(f)}): {ln[:70]}")
        en, ar, pos, ex, exar, coll = [x.strip() for x in f]
        colls = [c.strip() for c in coll.split(";") if c.strip()]
        w = {"en": en, "ar": ar, "pos": pos, "example": ex, "exampleAr": exar, "collocations": colls}
        cur["words"].append(w)

# --- التحقق من القائمة المعتمدة
official = {}
for ln in open(os.path.join(SRC, "official_words.txt"), encoding="utf-8"):
    if ln.strip():
        k, v = ln.split(":", 1); official[int(k)] = [x.strip() for x in v.split(",")]
errors = []
if [d["day"] for d in days] != list(range(1, 31)): errors.append("ترتيب الأيام غير سليم")
for d in days:
    got = [w["en"] for w in d["words"]]
    if got != official[d["day"]]: errors.append(f"اليوم {d['day']} لا يطابق القائمة المعتمدة: {got} ≠ {official[d['day']]}")
    for i, w in enumerate(d["words"], 1):
        w["id"] = f"v{d['day']:02d}-{i:02d}"; w["day"] = d["day"]
        for k in ["en", "ar", "pos", "example", "exampleAr"]:
            if not w[k]: errors.append(f"{w['id']} حقل فارغ: {k}")
        if len(w["collocations"]) < 3: errors.append(f"{w['id']} collocations أقل من 3")
        if not contains(w["example"], w["en"]): errors.append(f"{w['id']} المثال لا يحتوي الكلمة «{w['en']}»")
        if not re.search(r"[\u0600-\u06FF]", w["ar"]) or not re.search(r"[\u0600-\u06FF]", w["exampleAr"]): errors.append(f"{w['id']} الترجمة ليست عربية")
allw = [w for d in days for w in d["words"]]
if len(allw) != 300: errors.append(f"عدد الكلمات {len(allw)} ≠ 300")
if len({w['en'] for w in allw}) != 300: errors.append("تكرار كلمة")
if len({w['id'] for w in allw}) != 300: errors.append("تكرار معرّف")

# --- الأسئلة: لكل كلمة سؤال واحد، النوع يتناوب
singles = [w for w in allw if "/" not in w["pos"]]
def pick(pool, n, seed):
    pool = list(pool); out = []; i = seed
    while pool and len(out) < n:
        out.append(pool.pop(i % len(pool))); i = i * 7 + 3
    return out
for d in days:
    for i, w in enumerate(d["words"]):
        kind = "meaning" if (i + d["day"]) % 2 == 0 else "cloze"
        seed = d["day"] * 31 + i * 5
        bad = cluster_of(w["en"]) | {w["en"]}
        if kind == "meaning":
            same = [x for x in d["words"] if x["en"] not in bad and x["ar"] != w["ar"]]
            ds = pick(same, 3, seed)
            if len(ds) < 3: errors.append(f"{w['id']} مشتّتات المعنى غير كافية")
        else:
            allowed = ALLOWED[group(w["pos"])]
            pool = [x for x in singles if group(x["pos"]) in allowed and x["en"] not in bad
                    and not contains(w["example"], x["en"]) and x["ar"] != w["ar"]]
            near = [x for x in pool if abs(x["day"] - d["day"]) <= 3]
            ds = pick(near, 2, seed) + pick([x for x in pool if x not in near], 1, seed + 1)
            if len(ds) < 3: ds = pick(pool, 3, seed)
        opts = [w["id"]] + [x["id"] for x in ds]
        if len(set(opts)) != 4: errors.append(f"{w['id']} خيارات غير فريدة")
        d["quiz"].append({"id": f"q{d['day']:02d}-{i+1:02d}", "wordID": w["id"], "kind": kind, "options": opts})
if errors:
    print("\n".join(errors[:60])); print(f"{len(errors)} خطأ"); sys.exit(1)
json.dump({"version": 1, "days": days}, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"OK: {len(days)} قائمة، {len(allw)} كلمة، {sum(len(d['quiz']) for d in days)} سؤال → {os.path.relpath(OUT)}")

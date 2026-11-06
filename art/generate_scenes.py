#!/usr/bin/env python3
"""Feel's painterly scene library: prompts, generation, import and review.

Shared look lives in art/style.json; each city in art/cities/<id>.json.
Every scene is one city x season x time of day x sky, named
    {city}_{season}_{time}_{sky}.heic      e.g. sandiego_winter_dusk_rain.heic
and lands in Feel/Scenes/, where the app picks it up automatically.
Feel/Scenes/regions.json (written by this script) tells the app where each city is.

Commands (FILTERS are substrings matched against scene names; any match counts)
    status [--city X] [-v]        how many scenes exist per city (-v lists them)
    prompts                       write art/prompts.csv (name, prompt) for any image tool
    generate [FILTERS] [--city X] create missing scenes with the OpenAI Images API
             [--workers N] [--quality Q] [--model M] [--limit N] [--force]
    import <folder>               bring in images made elsewhere, named by scene name
    sheet [--city X]              build art/contact-sheet.html to review every painting
    migrate                       convert old .jpg scenes to .heic

Only standard library + macOS `sips`.
"""
import argparse
import base64
import concurrent.futures as cf
import csv
import hashlib
import html
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent
STYLE = json.loads((HERE / "style.json").read_text())
CITIES = {c["id"]: c for c in (json.loads(p.read_text()) for p in sorted((HERE / "cities").glob("*.json")))}
OUT = HERE.parent / "Feel" / "Scenes"
SEASONS = ["autumn", "winter", "spring", "summer"]
MODEL_CANDIDATES = ("gpt-image-2.6-flare", "gpt-image-2.5-sunburst", "gpt-image-2.5-flare",
                    "gpt-image-1.5", "gpt-image-1")
_print_lock = threading.Lock()


def say(*a):
    with _print_lock:
        print(*a, flush=True)


# MARK: - Scenes

def combos(cities=None):
    for cid, c in CITIES.items():
        if cities and cid not in cities:
            continue
        for season in SEASONS:
            for t in STYLE["times"]:
                for sky in c["skies"]:
                    only = c.get("skyOnlyInSeasons", {}).get(sky)
                    if only and season not in only:
                        continue
                    yield cid, season, t, sky


def name_for(cid, season, t, sky):
    return f"{cid}_{season}_{t}_{sky}"


def vantage_for(cid, season, t, sky):
    # Deterministic, so re-running gives each scene the same place.
    h = int(hashlib.sha256(f"{cid}/{season}/{t}/{sky}".encode()).hexdigest(), 16)
    v = CITIES[cid]["vantages"]
    return v[h % len(v)]


def prompt_for(cid, season, t, sky):
    c = CITIES[cid]
    avoid = STYLE["avoid"] + (" Also avoid " + c["avoidExtra"] if c.get("avoidExtra") else "")
    return STYLE["template"].format(
        vantage=vantage_for(cid, season, t, sky),
        cityName=c["cityName"],
        season=c["seasons"][season],
        time=STYLE["times"][t],
        sky=c.get("skyOverrides", {}).get(sky, STYLE["skies"][sky]),
        style=STYLE["style"],
        composition=STYLE["composition"],
        avoid=avoid,
    )


def existing(name):
    for ext in (".heic", ".jpg"):
        p = OUT / f"{name}{ext}"
        if p.exists():
            return p
    return None


def select(filters=None, cities=None):
    return [c for c in combos(cities)
            if not filters or any(f in name_for(*c) for f in filters)]


# MARK: - Files

def to_heic(src: pathlib.Path, dst: pathlib.Path):
    """Cover-crop to the configured portrait size and save as HEIC via sips."""
    w, h = (int(x) for x in STYLE["image"]["size"].split("x"))
    dst.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        mid = pathlib.Path(tmp) / "mid.png"
        run = lambda *a: subprocess.run(list(a), check=True, capture_output=True, text=True).stdout
        run("sips", "-s", "format", "png", str(src), "--out", str(mid))
        info = run("sips", "-g", "pixelWidth", "-g", "pixelHeight", str(mid))
        sw = int(info.split("pixelWidth:")[1].split()[0])
        sh = int(info.split("pixelHeight:")[1].split()[0])
        scale = max(w / sw, h / sh)
        run("sips", "-z", str(round(sh * scale)), str(round(sw * scale)), str(mid))
        run("sips", "-c", str(h), str(w), str(mid))
        run("sips", "-s", "format", "heic", "-s", "formatOptions", str(STYLE["image"]["heicQuality"]),
            str(mid), "--out", str(dst))


def write_regions():
    """The app reads this to decide which city's paintings to show."""
    OUT.mkdir(parents=True, exist_ok=True)
    data = [{"id": c["id"], "regions": c["regions"], "fallbacks": c.get("fallbacks", [])}
            for c in CITIES.values() if c["regions"]]
    (OUT / "regions.json").write_text(json.dumps(data, indent=2) + "\n")


# MARK: - Commands

def cmd_status(args):
    write_regions()
    cities = [args.city] if args.city else list(CITIES)
    for cid in cities:
        rows = select(cities=[cid])
        have = [r for r in rows if existing(name_for(*r))]
        by_season = {s: (sum(1 for r in have if r[1] == s), sum(1 for r in rows if r[1] == s)) for s in SEASONS}
        seasons = "  ".join(f"{s} {a}/{b}" for s, (a, b) in by_season.items())
        say(f"{cid:9} {len(have):3}/{len(rows):<3}  {seasons}")
        if args.verbose:
            for r in rows:
                say(f"    [{'x' if r in have else ' '}] {name_for(*r)}")


def cmd_prompts(_):
    dst = HERE / "prompts.csv"
    rows = list(combos())
    with dst.open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["name", "prompt"])
        for c in rows:
            w.writerow([name_for(*c), prompt_for(*c)])
    say(f"Wrote {len(rows)} prompts to {dst}")


def _request(key, model, quality, combo):
    body = json.dumps({
        "model": model,
        "prompt": prompt_for(*combo),
        "size": STYLE["image"]["size"],
        "quality": quality,
        "n": 1,
    }).encode()
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations", data=body,
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as r:
        data = json.loads(r.read())["data"][0]
    if "b64_json" in data:
        return base64.b64decode(data["b64_json"])
    return urllib.request.urlopen(data["url"], timeout=120).read()


def _save(raw: bytes, name: str):
    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tmp:
        tmp.write(raw)
    try:
        to_heic(pathlib.Path(tmp.name), OUT / f"{name}.heic")
        old = OUT / f"{name}.jpg"
        if old.exists():
            old.unlink()
    finally:
        os.unlink(tmp.name)


def _generate_one(key, model, quality, combo, idx, total):
    """Returns True on success. Retries on rate limits and transient errors."""
    name = name_for(*combo)
    for attempt in range(4):
        try:
            _save(_request(key, model, quality, combo), name)
            say(f"  [{idx}/{total}] {name}")
            return True
        except urllib.error.HTTPError as e:
            msg = e.read().decode()[:300]
            if e.code in (429, 500, 502, 503) and attempt < 3:
                wait = 15 * (attempt + 1)
                say(f"  [{idx}/{total}] {name}: HTTP {e.code}, retrying in {wait}s")
                time.sleep(wait)
                continue
            say(f"  [{idx}/{total}] {name}: FAILED HTTP {e.code} {msg}")
            return False
        except Exception as e:  # network hiccup
            if attempt < 3:
                time.sleep(10)
                continue
            say(f"  [{idx}/{total}] {name}: FAILED {e}")
            return False


def cmd_generate(args):
    key = os.environ.get("OPENAI_API_KEY")
    if not key:
        sys.exit("Set OPENAI_API_KEY first (or use `prompts` and any image tool, then `import`).")
    write_regions()
    cities = [args.city] if args.city else None
    todo = [c for c in select(args.filters, cities) if args.force or not existing(name_for(*c))]
    if args.limit:
        todo = todo[: args.limit]
    if not todo:
        say("Nothing to generate: every matching scene already exists.")
        return
    quality = args.quality or STYLE["image"]["quality"]
    total = len(todo)
    say(f"Generating {total} scene(s) at quality '{quality}' with {args.workers} in parallel")

    # Find a model that exists, using the first scene as the probe.
    candidates = [args.model] if args.model else list(MODEL_CANDIDATES)
    model = None
    first = todo[0]
    for m in candidates:
        try:
            _save(_request(key, m, quality, first), name_for(*first))
            model = m
            say(f"  using model {m}")
            say(f"  [1/{total}] {name_for(*first)}")
            break
        except urllib.error.HTTPError as e:
            msg = e.read().decode()
            if e.code in (400, 404) and "does not exist" in msg:
                say(f"  model {m} not available")
                continue
            sys.exit(f"  {name_for(*first)}: HTTP {e.code} {msg[:400]}")
    if not model:
        sys.exit("No image model available. Pass --model with a current model name.")

    ok = 1
    with cf.ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = [pool.submit(_generate_one, key, model, quality, c, i, total)
                   for i, c in enumerate(todo[1:], 2)]
        ok += sum(1 for f in cf.as_completed(futures) if f.result())
    say(f"Done: {ok}/{total} generated with {model}. Review with: python3 art/generate_scenes.py sheet")


def cmd_import(args):
    src = pathlib.Path(args.folder).expanduser()
    valid = {name_for(*c) for c in combos()}
    n = 0
    for f in sorted(src.iterdir()):
        if f.suffix.lower() not in {".png", ".jpg", ".jpeg", ".webp", ".heic", ".tif", ".tiff"}:
            continue
        if f.stem not in valid:
            say(f"  skip {f.name}: not a scene name (see `status -v`)")
            continue
        to_heic(f, OUT / f"{f.stem}.heic")
        n += 1
        say(f"  {f.stem}")
    write_regions()
    say(f"Imported {n} scene(s) into {OUT}")


def cmd_migrate(_):
    n = 0
    for jpg in sorted(OUT.glob("*.jpg")):
        to_heic(jpg, jpg.with_suffix(".heic"))
        jpg.unlink()
        n += 1
        say(f"  {jpg.stem}")
    write_regions()
    say(f"Converted {n} scene(s) to HEIC")


def cmd_sheet(args):
    """One HTML page with every scene, grouped by city and season, missing ones marked."""
    thumbs = HERE / ".thumbs"
    thumbs.mkdir(exist_ok=True)
    cities = [args.city] if args.city else list(CITIES)
    parts = ["<!doctype html><meta charset=utf-8><title>Feel scenes</title><style>",
             "body{font:13px -apple-system,sans-serif;background:#111;color:#ddd;margin:24px}",
             "h1{font-weight:500}h2{margin:32px 0 8px;font-weight:500}h3{margin:16px 0 6px;color:#999;font-weight:500}",
             ".g{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px}",
             "figure{margin:0}img,.m{width:100%;aspect-ratio:2/3;object-fit:cover;border-radius:6px;background:#222}",
             ".m{display:flex;align-items:center;justify-content:center;color:#555}",
             "figcaption{margin-top:4px;color:#aaa}code{color:#777;font-size:11px}</style>",
             "<h1>Feel scenes</h1><p>Regenerate one: <code>art/paint.sh --force NAME</code></p>"]
    for cid in cities:
        rows = select(cities=[cid])
        have = sum(1 for r in rows if existing(name_for(*r)))
        parts.append(f"<h2>{html.escape(CITIES[cid]['cityName'])} <small>({have}/{len(rows)})</small></h2>")
        for season in SEASONS:
            srows = [r for r in rows if r[1] == season]
            if not any(existing(name_for(*r)) for r in srows):
                continue
            parts.append(f"<h3>{season}</h3><div class=g>")
            for r in srows:
                name = name_for(*r)
                p = existing(name)
                label = f"{r[2]} · {r[3]}"
                if p:
                    t = thumbs / f"{name}.jpg"
                    if not t.exists() or t.stat().st_mtime < p.stat().st_mtime:
                        subprocess.run(["sips", "-Z", "480", "-s", "format", "jpeg", str(p), "--out", str(t)],
                                       check=True, capture_output=True)
                    parts.append(f"<figure><a href='../Feel/Scenes/{p.name}'><img src='.thumbs/{t.name}' loading=lazy></a>"
                                 f"<figcaption>{label}<br><code>{name}</code></figcaption></figure>")
                else:
                    parts.append(f"<figure><div class=m>missing</div><figcaption>{label}<br><code>{name}</code></figcaption></figure>")
            parts.append("</div>")
    dst = HERE / "contact-sheet.html"
    dst.write_text("\n".join(parts))
    say(f"Wrote {dst}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("status")
    s.add_argument("--city", choices=list(CITIES))
    s.add_argument("-v", "--verbose", action="store_true")
    s.set_defaults(fn=cmd_status)

    sub.add_parser("prompts").set_defaults(fn=cmd_prompts)

    g = sub.add_parser("generate")
    g.add_argument("filters", nargs="*", help="substrings, e.g. autumn winter sandiego_winter")
    g.add_argument("--city", choices=list(CITIES))
    g.add_argument("--workers", type=int, default=4)
    g.add_argument("--quality", help="low | medium | high | xhigh | max (default from style.json)")
    g.add_argument("--model", help="force a model (default: newest available)")
    g.add_argument("--limit", type=int, help="stop after N scenes")
    g.add_argument("--force", action="store_true", help="regenerate existing scenes")
    g.set_defaults(fn=cmd_generate)

    im = sub.add_parser("import")
    im.add_argument("folder")
    im.set_defaults(fn=cmd_import)

    sh = sub.add_parser("sheet")
    sh.add_argument("--city", choices=list(CITIES))
    sh.set_defaults(fn=cmd_sheet)

    sub.add_parser("migrate").set_defaults(fn=cmd_migrate)

    args = p.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()

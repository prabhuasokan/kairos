#!/usr/bin/env python3
"""Build tools/words/out/review.html: a year of felt-weather words for every region."""
import collections
import datetime as dt
import html
import json
import pathlib
import random
import zoneinfo

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE / "out"
ORDER = ["manhattan", "nyc", "lajolla", "sandiego", "sf", "bayarea", "phoenix", "chennai"]
SLOTS = [7, 10, 13, 16, 19, 22]
# frigid … scorching
COLORS = ["#2b3a8c", "#3557b7", "#4a7fd0", "#6aa3dd", "#93c1e4", "#bfe0d9",
          "#e5efc1", "#f6dc8e", "#f3b062", "#e7773f", "#c8432e"]
INK = ["#fff", "#fff", "#fff", "#10223a", "#10223a", "#14302a", "#2e3510", "#3d2c05", "#3d2005", "#fff", "#fff"]

e = html.escape


def local(t, tz):
    return dt.datetime.fromtimestamp(t, tz)


def region_html(d):
    tz = zoneinfo.ZoneInfo(d["tz"])
    hs = d["hours"]
    by = {}
    for h in hs:
        lt = local(h["t"], tz)
        by[(lt.date(), lt.hour)] = h

    day = [h for h in hs if 7 <= local(h["t"], tz).hour <= 21]
    top = collections.Counter(h["headline"] for h in day).most_common(20)
    comp = collections.Counter(h.get("compound") for h in day if h.get("compound")).most_common()
    changes = sum(1 for a, b in zip(hs, hs[1:]) if a["headline"] != b["headline"]) / len(hs)

    p = [f"<section id='{d['id']}'><h2>{e(d['name'])}</h2>"]
    p.append(f"<p class=stat>{len(set(h['headline'] for h in hs))} different headlines over the year · "
             f"headline changes in {changes:.0%} of hours · "
             f"a trend phrase on {sum(1 for h in hs if h.get('trend')) / len(hs):.0%} of hours</p>")

    p.append("<div class=cols><div><h3>Most common, 7 am to 9 pm</h3><table class=bars>")
    mx = top[0][1]
    for w, n in top:
        p.append(f"<tr><td>{e(w)}</td><td><span style='width:{n / mx * 100:.0f}%'></span></td>"
                 f"<td class=n>{n / len(day):.0%}</td></tr>")
    p.append("</table></div><div><h3>Compound words used</h3><table class=bars>")
    if comp:
        mc = comp[0][1]
        for w, n in comp:
            p.append(f"<tr><td>{e(w)}</td><td><span style='width:{n / mc * 100:.0f}%'></span></td>"
                     f"<td class=n>{n / len(day):.0%}</td></tr>")
    p.append("</table></div></div>")

    # The year, as words
    p.append("<h3>The year in words <small>(hover a cell for the facts)</small></h3>")
    dates = sorted({k[0] for k in by})
    months = collections.OrderedDict()
    for dd in dates:
        months.setdefault((dd.year, dd.month), []).append(dd)
    for (y, m), days in months.items():
        p.append(f"<details{' open' if m in (11, 12, 1) else ''}><summary>{dt.date(y, m, 1):%B %Y}</summary>"
                 "<table class=year><tr><th></th>" + "".join(
                     f"<th>{dt.time(s):%-I %p}</th>" for s in SLOTS) + "</tr>")
        for dd in days:
            p.append(f"<tr><th>{dd:%a %-d}</th>")
            for s in SLOTS:
                h = by.get((dd, s))
                if not h:
                    p.append("<td></td>")
                    continue
                tip = " · ".join(h["facts"])
                tr = f" — {h['trend']}" if h.get("trend") else ""
                w = h["warmth"]
                p.append(f"<td style='background:{COLORS[w]};color:{INK[w]}' title='{e(tip + tr)}'>"
                         f"{e(h['headline'])}</td>")
            p.append("</tr>")
        p.append("</table></details>")

    # Random hours with everything
    p.append("<h3>Random hours, in full</h3><div class=cards>")
    rng = random.Random(d["id"])
    for h in sorted(rng.sample(day, 24), key=lambda h: h["t"]):
        lt = local(h["t"], tz)
        w = h["warmth"]
        p.append(f"<div class=card><div class=when>{lt:%a %b %-d, %-I %p}</div>"
                 f"<div class=head style='border-color:{COLORS[w]}'>{e(h['headline'])}</div>"
                 + (f"<div class=trend>{e(h['trend'])}</div>" if h.get("trend") else "")
                 + f"<div class=ev>{e(' · '.join(h['evidence']))}</div>"
                 f"<details><summary>all facts</summary><ul>"
                 + "".join(f"<li>{e(x)}</li>" for x in h["facts"])
                 + "</ul><ul class=dims>" + "".join(f"<li>{e(x)}</li>" for x in h["dims"])
                 + "</ul></details></div>")
    p.append("</div></section>")
    return "\n".join(p)


def main():
    regions = [json.loads((OUT / f"{r}.json").read_text()) for r in ORDER if (OUT / f"{r}.json").exists()]
    css = """
    :root{--bg:#f6f5f1;--fg:#1d1d1b;--mut:#6b6a64;--card:#fff;--line:#e4e2da}
    @media (prefers-color-scheme:dark){:root{--bg:#141413;--fg:#ecebe6;--mut:#9a9890;--card:#1f1f1d;--line:#33322e}}
    body{font:14px/1.5 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);margin:0;padding:24px max(16px,4vw)}
    h1{font-weight:500;margin:0 0 4px}h2{font-weight:500;margin:48px 0 4px;font-size:22px}
    h3{font-weight:500;margin:24px 0 8px;font-size:15px}small{color:var(--mut);font-weight:400}
    .stat,.lede{color:var(--mut)}nav a{margin-right:14px;color:var(--fg)}
    .cols{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:24px}
    .bars{width:100%;border-collapse:collapse}.bars td{padding:2px 6px 2px 0;white-space:nowrap}
    .bars td:nth-child(2){width:100%}.bars span{display:block;height:10px;border-radius:3px;background:#c9a96e}
    .n{color:var(--mut);text-align:right}
    details{margin:6px 0}summary{cursor:pointer;color:var(--mut)}
    .year{border-collapse:separate;border-spacing:2px;font-size:12px;width:100%;table-layout:fixed}
    .year th{font-weight:400;color:var(--mut);text-align:left;width:64px}
    .year td{padding:4px 6px;border-radius:4px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
    .cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:12px}
    .card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:12px 14px}
    .when{color:var(--mut);font-size:12px}.head{font-size:22px;border-left:4px solid;padding-left:8px;margin:4px 0}
    .trend{font-style:italic}.ev{color:var(--mut);font-size:13px;margin-top:4px}
    ul{margin:6px 0;padding-left:18px;font-size:12px}.dims{color:var(--mut)}
    .legend span{display:inline-block;padding:2px 8px;border-radius:4px;margin:2px;font-size:12px}
    """
    bands = ["frigid", "bitter", "cold", "chilly", "cool", "mild", "pleasant", "warm", "hot", "sweltering", "scorching"]
    legend = "".join(f"<span style='background:{c};color:{i}'>{b}</span>" for c, i, b in zip(COLORS, INK, bands))
    page = (f"<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width,initial-scale=1'>"
            f"<title>Feel words review</title><style>{css}</style>"
            "<h1>Feel words: one real year</h1>"
            "<p class=lede>What the word engine says for every hour from Nov 2025 to Oct 2026, using real "
            "historical weather. Color shows warmth. Hover any cell for the facts behind the words.</p>"
            f"<p class=legend>{legend}</p><nav>"
            + "".join(f"<a href='#{r['id']}'>{e(r['name'])}</a>" for r in regions) + "</nav>"
            + "".join(region_html(r) for r in regions))
    (OUT / "review.html").write_text(page)
    print(f"Wrote {OUT / 'review.html'}")


if __name__ == "__main__":
    main()

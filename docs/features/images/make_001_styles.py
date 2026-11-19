#!/usr/bin/env python3
"""Concept pictures for the lock-screen card's look (feature 001): two styles, three moments each.

  A. Palette: the card and the minute bars take the colour of the rain's intensity, with a few
     drawn drops on the glass.
  B. Rendered glass: the same palette over rain-on-glass stills rendered in Blender
     (glass/render_glass.py), one per intensity.

Run:  python3 docs/features/images/make_001_styles.py
Writes 001-style-a-palette.png and 001-style-b-glass.png next to this file.
"""
import base64
import math
import pathlib
import random
import subprocess

HERE = pathlib.Path(__file__).resolve().parent
W, H = 390, 844
SERIF = "New York, 'Iowan Old Style', Georgia, serif"
SANS = "-apple-system, 'SF Pro Text', 'Helvetica Neue', Helvetica, Arial, sans-serif"
CW, CH = W - 32, 160          # the card

# The staged hour: pouring, easing from minute 20, dry by minute 28.
RAIN = [11 + 2 * math.sin(m * 1.7) if m < 20 else 2.4 * (28 - m) / 8 if m < 28 else 0 for m in range(60)]


def clock(m):
    t = 9 * 60 + 41 + m
    return f"{(t // 60 - 1) % 12 + 1}:{t % 60:02d}"


def level(r):
    return 0 if r < 0.05 else 1 if r < 0.5 else 2 if r < 2.5 else 3 if r < 7.6 else 4


# Bright tones for bars and accents; deep tones for the card behind them.
BAR = ["#F2C978", "#C9CFD8", "#8FC8F5", "#5C8DFF", "#8B7BFF"]
DEEP = [("#3A2810", "#6E4B1C"), ("#24272D", "#3A3F48"), ("#0F2236", "#1D4466"),
        ("#101C45", "#22388A"), ("#17123A", "#33277A")]


def mix(a, b, t):
    a, b = [int(a[i:i + 2], 16) for i in (1, 3, 5)], [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(a, b))


def bar_color(r):
    """Continuous: the colour slides between levels with the rate."""
    if r < 0.05:
        return BAR[0]
    stops = [(0.05, BAR[1]), (0.5, BAR[2]), (2.5, BAR[3]), (7.6, BAR[4]), (14, BAR[4])]
    for (r0, c0), (r1, c1) in zip(stops, stops[1:]):
        if r <= r1:
            return mix(c0, c1, (math.log(r) - math.log(r0)) / (math.log(r1) - math.log(r0)))
    return BAR[4]


def text(x, y, s, size, family=SANS, weight=400, fill="#fff", opacity=1.0, anchor="start", italic=False):
    st = " font-style='italic'" if italic else ""
    return (f"<text x='{x}' y='{y}' font-family=\"{family}\" font-size='{size}' font-weight='{weight}'"
            f" fill='{fill}' fill-opacity='{opacity}' text-anchor='{anchor}'{st}>{s}</text>")


def bars(x, y, w, h, now, marker):
    step = w / 60
    out = []
    for m, r in enumerate(RAIN):
        bh = 1.5 if r < 0.05 else h * (0.14 + 0.86 * min(1, (r / 10) ** 0.5))
        op = 0.3 if m < now else 1
        col = bar_color(r) if r >= 0.05 else "#ffffff"
        if r < 0.05:
            op *= 0.35
        out.append(f"<rect x='{x + m * step:.2f}' y='{y + h - bh:.2f}' width='{step * 0.66:.2f}' height='{bh:.2f}'"
                   f" rx='1' fill='{col}' fill-opacity='{op}'/>")
    if marker is not None:
        out.append(f"<rect x='{x + marker * step + step * 0.33 - 1.25:.2f}' y='{y - 4}' width='2.5' height='{h + 8}'"
                   f" rx='1.25' fill='#fff'/>")
    return "".join(out)


def cloud(x, y, color):
    return (f"<g fill='{color}'><circle cx='{x}' cy='{y}' r='5'/><circle cx='{x + 6}' cy='{y - 3}' r='6.5'/>"
            f"<circle cx='{x + 12}' cy='{y}' r='5'/><rect x='{x}' y='{y - 1}' width='12' height='6'/></g>"
            + "".join(f"<line x1='{x + 2 + k * 4}' y1='{y + 8}' x2='{x + k * 4}' y2='{y + 12}' stroke='{color}'"
                      f" stroke-width='1.6' stroke-linecap='round'/>" for k in range(3)))


def sun(x, y, color):
    rays = "".join(f"<line x1='{x + 6 + 8 * math.cos(a):.1f}' y1='{y + 6 * math.sin(a):.1f}' x2='{x + 6 + 11 * math.cos(a):.1f}'"
                   f" y2='{y + 9 * math.sin(a) * 1.22:.1f}' stroke='{color}' stroke-width='1.8' stroke-linecap='round'/>"
                   for a in [k * math.pi / 4 for k in range(8)])
    return f"<circle cx='{x + 6}' cy='{y}' r='5' fill='{color}'/>" + rays


def drawn_drops(n, seed):
    rng = random.Random(seed)
    out = []
    for _ in range(n):
        r = 1 + 5 * rng.random() ** 2.5
        x, y = rng.uniform(0, CW), rng.uniform(0, CH)
        out.append(f"<ellipse cx='{x:.1f}' cy='{y:.1f}' rx='{r:.1f}' ry='{r * 1.12:.1f}' fill='url(#drop)'/>"
                   f"<ellipse cx='{x - r * 0.3:.1f}' cy='{y - r * 0.35:.1f}' rx='{r * 0.28:.1f}' ry='{r * 0.2:.1f}'"
                   f" fill='#fff' fill-opacity='0.55'/>")
    return "".join(out)


STATES = [
    # time offset, headline, detail, button, marker, glass still, drawn drops
    dict(now=0, head="Pouring until 10:01", detail="Then drizzle, dry by 10:09.",
         button=("Tell me when it's dry · 10:09", True), still="pouring", drops=46,
         caption="Pouring now"),
    dict(now=22, head="Drizzle until 10:09", detail="Then dry.",
         button=("I'll tell you at 10:09", False), still="drizzle", drops=18,
         caption="Easing, reminder set"),
    dict(now=30, head="Dry since 10:09, as forecast", detail="Open Kairos for the next hour.",
         button=None, still="dry", drops=3, caption="Dry: the card warms"),
]


def card(st, style, uid):
    lvl = level(RAIN[min(st["now"], 59)])
    top, bottom = DEEP[lvl]
    h = CH if st["button"] else 118
    defs = (f"<defs><clipPath id='clip{uid}'><rect width='{CW}' height='{h}' rx='24'/></clipPath>"
            f"<linearGradient id='bg{uid}' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='{top}'/>"
            f"<stop offset='1' stop-color='{bottom}'/></linearGradient>"
            f"<linearGradient id='scrim{uid}' x1='0' y1='0' x2='1' y2='0'><stop offset='0' stop-color='#000' stop-opacity='0.62'/>"
            f"<stop offset='0.75' stop-color='#000' stop-opacity='0.25'/><stop offset='1' stop-color='#000' stop-opacity='0.12'/></linearGradient>"
            "<radialGradient id='drop' cx='0.5' cy='0.6' r='0.6'><stop offset='0' stop-color='#fff' stop-opacity='0.05'/>"
            "<stop offset='0.75' stop-color='#fff' stop-opacity='0.12'/><stop offset='1' stop-color='#fff' stop-opacity='0.45'/></radialGradient>"
            "</defs>")
    if style == "a":
        back = f"<rect width='{CW}' height='{h}' fill='url(#bg{uid})'/>" + drawn_drops(st["drops"], uid)
    else:
        img = base64.b64encode((HERE / "glass" / f"glass_{st['still']}.png").read_bytes()).decode()
        back = (f"<image width='{CW}' height='{CH}' preserveAspectRatio='xMidYMid slice' href='data:image/png;base64,{img}'/>"
                f"<rect width='{CW}' height='{h}' fill='url(#scrim{uid})'/>"
                f"<rect width='{CW}' height='{h}' fill='{top}' fill-opacity='0.18'/>")
    body = [defs, f"<g clip-path='url(#clip{uid})'>{back}</g>",
            f"<rect width='{CW}' height='{h}' rx='24' fill='none' stroke='#fff' stroke-opacity='0.14'/>",
            text(16, 36, st["head"], 21, family=SERIF),
            cloud(CW - 30, 26, BAR[lvl]) if lvl else sun(CW - 30, 26, BAR[0]),
            text(16, 56, st["detail"], 13, family=SERIF, italic=True, opacity=0.85),
            bars(19, 72, CW - 38, 24, st["now"], None if not st["button"] else st["now"])]
    if st["button"]:
        label, filled = st["button"]
        fill = BAR[lvl] if filled else "#ffffff"
        body.append(f"<rect x='16' y='114' width='{CW - 32}' height='30' rx='15' fill='{fill}'"
                    f" fill-opacity='{0.95 if filled else 0.14}'/>")
        body.append(text(CW / 2, 133.5, label, 12.5, weight=600,
                         fill="#10131c" if filled else "#fff", anchor="middle"))
    return "".join(body)


def phone(ox, oy, st, style, uid):
    p = [f"<g transform='translate({ox},{oy})'>",
         f"<defs><linearGradient id='wall{uid}' x1='0' y1='0' x2='0.4' y2='1'><stop offset='0' stop-color='#2a2622'/>"
         f"<stop offset='0.6' stop-color='#4a4038'/><stop offset='1' stop-color='#1d1c24'/></linearGradient>"
         f"<clipPath id='ph{uid}'><rect width='{W}' height='{H}' rx='54'/></clipPath></defs>",
         f"<g clip-path='url(#ph{uid})'><rect width='{W}' height='{H}' fill='url(#wall{uid})'/></g>",
         f"<rect width='{W}' height='{H}' rx='54' fill='none' stroke='#0b0b0d' stroke-width='10'/>",
         f"<rect x='{W / 2 - 60}' y='18' width='120' height='34' rx='17' fill='#000'/>",
         text(W / 2, 112, "Wednesday, November 18", 19, weight=500, anchor="middle", opacity=0.9),
         text(W / 2, 196, clock(st["now"]), 86, weight=600, anchor="middle", opacity=0.95),
         f"<g transform='translate(16,{H - 330})'>{card(st, style, uid)}</g>",
         text(W / 2, H - 40, "Swipe up to open", 15, weight=500, anchor="middle", opacity=0.75),
         "</g>",
         text(ox + W / 2, oy + H + 34, st["caption"], 17, weight=500, fill="#d8d6cf", anchor="middle")]
    return "".join(p)


def page(name, title, sub, style):
    xs = [40 + i * (W + 50) for i in range(3)]
    width, height = xs[-1] + W + 40, 120 + H + 70
    body = "".join(phone(x, 120, st, style, f"{style}{i}") for i, (x, st) in enumerate(zip(xs, STATES)))
    svg = (f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {width} {height}' width='{width}' height='{height}'>"
           f"<rect width='{width}' height='{height}' fill='#17171a'/>"
           + text(40, 54, title, 24, family=SERIF, weight=500, fill="#ecebe6")
           + text(40, 84, sub, 15, fill="#a9a79f") + body + "</svg>")
    src = HERE / f"{name}.svg"
    src.write_text(svg)
    subprocess.run(["rsvg-convert", "-z", "1.5", "-o", str(HERE / f"{name}.png"), str(src)], check=True)
    src.unlink()
    print("wrote", HERE / f"{name}.png")


if __name__ == "__main__":
    page("001-style-a-palette", "Style A · Palette",
         "The card and every minute bar take the colour of the rain: indigo pouring, blue rain, sky drizzle, grey mist, gold dry.", "a")
    page("001-style-b-glass", "Style B · Rendered glass",
         "The same palette over rain-on-glass rendered in Blender, one still per intensity, darkened behind the words.", "b")

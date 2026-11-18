#!/usr/bin/env python3
"""Draws the concept images for feature 001 (rain on your walk).

Run:  python3 docs/features/images/make_001_concepts.py
Writes 001-lock-screen.svg and 001-in-app.svg next to this file (and PNGs when rsvg-convert exists).
These are our own sketches of the Kairos version, not copies of the post that inspired it.
"""
import math
import pathlib
import shutil
import subprocess

HERE = pathlib.Path(__file__).resolve().parent
W, H = 390, 844            # one phone, in points
SERIF = "New York, 'Iowan Old Style', Georgia, serif"
SANS = "-apple-system, 'SF Pro Text', 'Helvetica Neue', Helvetica, Arial, sans-serif"

# One hour of rain from 5:24: pouring, tapering from 5:44, dry by 5:52.
def rate(m):
    if m < 20:
        return 0.78 + 0.2 * math.sin(m * 1.7) * math.cos(m * 0.6)
    if m < 28:
        return 0.78 * (28 - m) / 8
    return 0.0

RAIN = [max(0.0, rate(m)) for m in range(60)]


def clock(m):
    t = 5 * 60 + 24 + m
    return f"{t // 60}:{t % 60:02d}"


def text(x, y, s, size, family=SANS, weight=400, fill="#fff", opacity=1.0, anchor="start", italic=False):
    st = " font-style='italic'" if italic else ""
    return (f"<text x='{x}' y='{y}' font-family=\"{family}\" font-size='{size}' font-weight='{weight}'"
            f" fill='{fill}' fill-opacity='{opacity}' text-anchor='{anchor}'{st}>{s}</text>")


def bars(x, y, w, h, window=None, labels=True, tint="#8fb6ff"):
    """Minute bars. window = (startMinute, minutes) draws the walk."""
    out = []
    step = w / 60
    for m, r in enumerate(RAIN):
        bh = max(2.0, r * h)
        inside = window and window[0] <= m < window[0] + window[1]
        out.append(f"<rect x='{x + m * step:.1f}' y='{y + h - bh:.1f}' width='{step * 0.62:.1f}' height='{bh:.1f}'"
                   f" rx='1' fill='{'#ffffff' if inside else tint}' fill-opacity='{1 if inside else (0.85 if r > 0 else 0.35)}'/>")
    if window:
        wx = x + window[0] * step - 3
        out.append(f"<rect x='{wx:.1f}' y='{y - 8}' width='{window[1] * step + 4:.1f}' height='{h + 16}' rx='9'"
                   f" fill='#fff' fill-opacity='0.14' stroke='#fff' stroke-opacity='0.75' stroke-width='1.2'/>")
    if labels:
        for m, s in [(0, "Now"), (16, "5:40"), (36, "6:00"), (56, "6:20")]:
            out.append(text(x + m * step, y + h + 16, s, 10.5, opacity=0.6))
    return "".join(out)


def phone(ox, oy, inner, mood="rain", lock=True, caption=None):
    gid = f"g{ox}{mood}"
    stops = {
        "rain": [("0", "#1c2433"), ("0.55", "#33384a"), ("1", "#6b4a3a")],
        "clear": [("0", "#27344d"), ("0.6", "#56617a"), ("1", "#c58a5c")],
    }[mood]
    p = [f"<g transform='translate({ox},{oy})'>",
         f"<defs><linearGradient id='{gid}' x1='0' y1='0' x2='0' y2='1'>"
         + "".join(f"<stop offset='{o}' stop-color='{c}'/>" for o, c in stops)
         + f"</linearGradient><clipPath id='c{gid}'><rect width='{W}' height='{H}' rx='54'/></clipPath></defs>",
         f"<g clip-path='url(#c{gid})'><rect width='{W}' height='{H}' fill='url(#{gid})'/>"]
    # Painted street lights, soft.
    for cx, cy, r, c, o in [(70, 640, 70, "#ffb46b", .35), (300, 700, 90, "#ff7a4a", .28), (200, 560, 50, "#7fd3ff", .18),
                            (330, 520, 36, "#ffe1a0", .25), (120, 760, 60, "#ffcf8a", .22)]:
        p.append(f"<circle cx='{cx}' cy='{cy}' r='{r}' fill='{c}' fill-opacity='{o}' filter='url(#soft)'/>")
    if mood == "rain":
        for i in range(46):
            x = (i * 73) % W
            y = (i * 131) % H
            p.append(f"<line x1='{x}' y1='{y}' x2='{x - 5}' y2='{y + 22}' stroke='#fff' stroke-opacity='0.10' stroke-width='1.2'/>")
    p.append("</g>")
    p.append(f"<rect width='{W}' height='{H}' rx='54' fill='none' stroke='#0b0b0d' stroke-width='10'/>")
    p.append(f"<rect x='{W / 2 - 60}' y='18' width='120' height='34' rx='17' fill='#000'/>")
    if lock:
        p.append(text(W / 2, 104, "Thursday, November 12", 19, weight=500, anchor="middle", opacity=0.92))
        p.append(text(W / 2, 186, "5:24", 86, weight=600, anchor="middle"))
    p.append(inner)
    p.append("</g>")
    if caption:
        p.append(text(ox + W / 2, oy + H + 34, caption, 17, weight=500, fill="#d8d6cf", anchor="middle"))
    return "".join(p)


def card(y, h, body, x=16):
    return (f"<rect x='{x}' y='{y}' width='{W - 2 * x}' height='{h}' rx='28' fill='#0c0e14' fill-opacity='0.58'"
            f" stroke='#fff' stroke-opacity='0.16'/>" + f"<g transform='translate({x},{y})'>{body}</g>")


def button(x, y, w, label, filled=False):
    return (f"<rect x='{x}' y='{y}' width='{w}' height='40' rx='20' fill='#fff' fill-opacity='{0.92 if filled else 0.12}'"
            f" stroke='#fff' stroke-opacity='{0 if filled else 0.3}'/>"
            + text(x + w / 2, y + 25.5, label, 14, weight=600, fill="#11131a" if filled else "#fff", anchor="middle"))


def scale(x, y, w, at):
    names = ["Dry", "Mist", "Drizzle", "Rain", "Pouring"]
    out = [f"<rect x='{x}' y='{y}' width='{w}' height='4' rx='2' fill='#fff' fill-opacity='0.22'/>",
           f"<circle cx='{x + w * at / 4}' cy='{y + 2}' r='6' fill='#fff'/>"]
    for i, n in enumerate(names):
        anchor = "start" if i == 0 else "end" if i == 4 else "middle"
        out.append(text(x + w * i / 4, y + 22, n, 11, weight=600 if i == at else 400,
                        opacity=1 if i == at else 0.55, anchor=anchor))
    return "".join(out)


def expanded(verdict, sub, window, at, buttons, footer=None, color="#fff"):
    cw = W - 32
    b = [text(20, 30, "Walk to the station · 8 min", 12.5, opacity=0.7),
         text(20, 70, verdict, 31, family=SERIF, weight=500, fill=color),
         text(20, 94, sub, 14.5, family=SERIF, italic=True, opacity=0.85),
         scale(20, 116, cw - 40, at),
         text(20 + window[0] * (cw - 40) / 60 + window[1] * (cw - 40) / 120, 170,
              f"{clock(window[0])} to {clock(window[0] + window[1])}", 12, weight=600, anchor="middle"),
         bars(20, 186, cw - 40, 62, window=window)]
    bx = 20
    for label, w, filled in buttons:
        b.append(button(bx, 280, w, label, filled))
        bx += w + 8
    hgt = 338
    if footer:
        b.append(text(cw / 2, 350, footer, 13, opacity=0.75, anchor="middle"))
        hgt = 368
    return card(232, hgt, "".join(b))


def page(name, width, height, title, body):
    svg = (f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {width} {height}' width='{width}' height='{height}'>"
           "<defs><filter id='soft' x='-50%' y='-50%' width='200%' height='200%'><feGaussianBlur stdDeviation='22'/></filter></defs>"
           f"<rect width='{width}' height='{height}' fill='#17171a'/>"
           + text(40, 50, title, 22, family=SERIF, weight=500, fill="#ecebe6") + body + "</svg>")
    out = HERE / f"{name}.svg"
    out.write_text(svg)
    if shutil.which("rsvg-convert"):
        subprocess.run(["rsvg-convert", "-o", str(HERE / f"{name}.png"), str(out)], check=True)
    print("wrote", out)


def lock_screen():
    cw = W - 32
    glance = card(232, 96, "".join([
        text(20, 38, "Pouring until 5:46.", 19, family=SERIF, weight=500),
        text(20, 62, "Dry by 5:52.", 19, family=SERIF, weight=500),
        text(20, 82, "Station walk · you leave at 5:30", 12, opacity=0.65),
        bars(cw - 128, 26, 108, 44, window=(6, 8), labels=False),
    ]))
    soaked = expanded("Soaked in 3 minutes", "Pouring now. It stops at 5:52.", (6, 8), 4,
                      [("Earlier", 82, False), ("Later", 82, False), ("Wait for dry · 5:52", 138, True)])
    dry = expanded("Dry the whole walk", "Leave at 5:52. No umbrella.", (28, 8), 0,
                   [("Earlier", 82, False), ("Later", 82, False), ("Leave now", 138, False)],
                   footer="✓  I'll tell you at 5:52", color="#bfe8b0")
    x = [40, 40 + W + 50, 40 + 2 * (W + 50)]
    body = (phone(x[0], 80, glance, caption="1. At a glance")
            + phone(x[1], 80, soaked, caption="2. Opened: the walk you planned")
            + phone(x[2], 80, dry, caption="3. After “Wait for dry”"))
    page("001-lock-screen", x[2] + W + 40, 80 + H + 70, "Rain on your walk: the lock screen (concept)", body)


def in_app():
    cw = W - 32
    home = "".join([
        text(28, 96, "Brooklyn", 15, weight=600),
        text(24, 250, "54°", 124, family=SERIF, weight=300),
        text(34, 302, "feels", 19, family=SERIF, italic=True, opacity=0.8),
        text(28, 470, "Pouring", 44, family=SERIF, weight=500),
        text(28, 502, "Heavy rain, easing before six.", 16, family=SERIF, italic=True, opacity=0.85),
        card(540, 262, "".join([
            text(20, 30, "Walk to the station · 8 min", 12.5, opacity=0.7),
            text(cw - 20, 30, "Edit", 12.5, weight=600, opacity=0.8, anchor="end"),
            text(20, 68, "A little damp", 30, family=SERIF, weight=500),
            text(20, 91, "Drizzle by then. Umbrella optional.", 14.5, family=SERIF, italic=True, opacity=0.85),
            text(20 + 20 * (cw - 40) / 60 + 8 * (cw - 40) / 120, 122, f"{clock(20)} to {clock(28)}", 12, weight=600, anchor="middle"),
            bars(20, 138, cw - 40, 60, window=(20, 8)),
            text(cw / 2, 244, "Drag the walk along the hour", 11.5, opacity=0.5, anchor="middle"),
        ])),
    ])
    row = lambda y, k, v: (text(20, y, k, 15, opacity=0.7) + text(cw - 20, y, v, 15, weight=600, anchor="end")
                           + f"<rect x='20' y='{y + 14}' width='{cw - 40}' height='1' fill='#fff' fill-opacity='0.12'/>")
    setup = card(300, 420, "".join([
        text(20, 44, "Your walk", 26, family=SERIF, weight=500),
        text(20, 68, "Kairos watches the rain for the minutes you're outside.", 12.5, opacity=0.65),
        row(116, "Called", "Walk to the station"),
        row(162, "Takes", "8 min"),
        row(208, "Usually leave", "5:30 pm, weekdays"),
        row(254, "Nudge me before I leave", "Off"),
        button(20, 300, cw - 40, "Watch this walk", True),
        text(cw / 2, 372, "Minute-by-minute rain is not available everywhere.", 11.5, opacity=0.5, anchor="middle"),
    ]))
    x = [40, 40 + W + 50]
    body = (phone(x[0], 80, home, lock=False, caption="4. In the app: drag to choose when")
            + phone(x[1], 80, setup, lock=False, caption="5. Setting up a walk"))
    page("001-in-app", x[1] + W + 40, 80 + H + 70, "Rain on your walk: in the app (concept)", body)


if __name__ == "__main__":
    lock_screen()
    in_app()

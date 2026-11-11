#!/usr/bin/env python3
"""Stage 7, the close: three cards of white serif text on black, one after the other.
"Not what the weather is." / "What the weather is for." / "Kairos". Then black.
The cards are PNGs made by endcards.swift in the app's own typeface.
  python3 stage7.py           # half-size draft  -> out/stage7_draft.mp4
  python3 stage7.py full      # 1080x2348        -> out/stage7.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30

LEAD = 0.5                    # black before the first line
# (card, fade in, hold, fade out, black after)
CARDS = [
    ("frames/end/1.png", 0.7, 1.7, 0.6, 0.25),
    ("frames/end/2.png", 0.7, 1.9, 0.6, 0.45),
    ("frames/end/3.png", 1.1, 2.6, 1.4, 0.6),
]


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    total = LEAD + sum(a + b + c + d for _, a, b, c, d in CARDS)
    inputs, chain, label, t = [], [f"color=black:s={W}x{H}:r={FPS}:d={total:.3f}[bg]"], "[bg]", LEAD
    for i, (png, fin, hold, fout, gap) in enumerate(CARDS):
        inputs += ["-loop", "1", "-t", f"{total:.3f}", "-i", str(HERE / png)]
        chain.append(f"[{i}]fps={FPS},format=rgba,fade=t=in:st={t:.3f}:d={fin}:alpha=1,"
                     f"fade=t=out:st={t + fin + hold:.3f}:d={fout}:alpha=1[c{i}]")
        chain.append(f"{label}[c{i}]overlay=shortest=0:eof_action=pass[v{i}]")
        label, t = f"[v{i}]", t + fin + hold + fout + gap
    size = "" if full else f"scale={W // 2}:{H // 2}:flags=lanczos,"
    chain.append(f"{label}{size}format=yuv420p[out]")
    out = OUT / ("stage7.mp4" if full else "stage7_draft.mp4")
    out.unlink(missing_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", ";".join(chain),
                    "-map", "[out]", "-an", "-t", f"{total:.3f}", "-c:v", "libx264", "-crf", "16",
                    "-preset", "slow", "-movflags", "+faststart", str(out)], check=True)
    print(f"{total:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

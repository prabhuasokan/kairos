#!/usr/bin/env python3
"""Stage 5 of the final teaser: San Diego's dial, in stage 3's rhythm. Now (83, Warm) -> 5 pm
golden dusk (68, Pleasant), hold; slowly to 8 pm under broken cloud (62, Mild), hold; on through
the night as the marine layer rolls in, to a foggy 7 am (57, Soupy), and stay there. One continuous recording at real
speed (footage/21_sd_reveal_dial.mp4): the app turns its own dial with exact pacing, using the
debug-only `-demoDial` and `-demoDialStops 7,10,21` launch arguments on the staged `coastDay` forecast, because simulated finger drags bunch up unpredictably.
  python3 stage5.py           # half-size draft  -> out/stage5_draft.mp4
  python3 stage5.py full      # 1080x2348        -> out/stage5.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
SRC = "footage/21_sd_reveal_dial.mp4"

# (from, to, speed) in the recording's own seconds. Below 1 plays slower.
PIECES = [
    # One take; the rests are shortened by lifting out a still stretch from the middle of each.
    (12.20, 14.95, 1.00),   # Now; round to 5 pm by 14, settles 14.6; Pleasant rests
    (16.10, 17.55, 1.00),   # ...then slowly to 8 pm by 17.2; Mild rests
    (19.22, 21.90, 1.00),   # ...then through the night to a foggy 7 am by 21.4; Soupy stays
]


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    size = f"{W}:{H}" if full else f"{W // 2}:{H // 2}"
    parts, total = [], 0.0
    for i, (a, b, sp) in enumerate(PIECES):
        parts.append(f"[0]trim={a}:{b},setpts=(PTS-STARTPTS)/{sp},fps={FPS},settb=AVTB[p{i}]")
        total += (b - a) / sp
    cat = "".join(f"[p{i}]" for i in range(len(PIECES)))
    fc = ";".join(parts) + f";{cat}concat=n={len(PIECES)}:v=1:a=0,scale={size}:flags=lanczos,setsar=1,format=yuv420p"
    out = OUT / ("stage5.mp4" if full else "stage5_draft.mp4")
    out.unlink(missing_ok=True)       # writing over an existing render can time out here
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(HERE / SRC), "-filter_complex", fc, "-an",
                    "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
                    str(out)], check=True)
    print(f"{total:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

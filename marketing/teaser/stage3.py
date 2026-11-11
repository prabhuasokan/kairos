#!/usr/bin/env python3
"""Stage 3 of the final teaser: the dial. Now -> 4 pm (64, Dreary), hold; slowly to 6 pm
(57, Cool), hold; on to 11 pm (49, Crisp), and stay there. One continuous recording at real
speed (footage/18_nyc_reveal_dial.mp4): the app turns its own dial with exact pacing, using the
debug-only `-demoDial` launch argument, because simulated finger drags bunch up unpredictably.
  python3 stage3.py           # half-size draft  -> out/stage3_draft.mp4
  python3 stage3.py full      # 1080x2348        -> out/stage3.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
SRC = "footage/18_nyc_reveal_dial.mp4"

# (from, to, speed) in the recording's own seconds. Below 1 plays slower.
PIECES = [
    # One take; as in San Diego (stage 5), each rest is cut to about half a second by lifting a
    # still stretch out of its middle.
    (13.85, 16.15, 1.00),   # Now; round to 4 pm by 15.7, settles 15.9; Dreary rests
    (17.25, 18.92, 1.00),   # ...then slowly to 6 pm, settles 18.67; Cool rests
    (20.15, 21.90, 1.00),   # ...then on to 11 pm, settles 21.4; Crisp stays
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
    out = OUT / ("stage3.mp4" if full else "stage3_draft.mp4")
    out.unlink(missing_ok=True)       # writing over an existing render can time out here
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(HERE / SRC), "-filter_complex", fc, "-an",
                    "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
                    str(out)], check=True)
    print(f"{total:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

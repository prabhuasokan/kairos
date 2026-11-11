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
    (7.20, 19.60, 1.00),    # Now 0.8s; 4 pm by 9.3, rests 2.5s; 6 pm by 13.3, rests 2s; 11 pm by 17.2, stays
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
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(HERE / SRC), "-filter_complex", fc, "-an",
                    "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
                    str(out)], check=True)
    print(f"{total:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

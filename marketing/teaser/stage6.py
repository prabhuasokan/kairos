#!/usr/bin/env python3
"""Stage 6, the last: Why. On San Diego's foggy dawn a tap lands on the Why button, the card comes
up over the forecasters' own notes, says "Putting it in plain words…" for a moment, and then
Apple Intelligence writes the explanation line by line. When the last line is in, fade to black.
One take (footage/22_sd_why.mp4, `-demoWhy`); only the wait for the model is shortened.
  python3 stage6.py           # half-size draft  -> out/stage6_draft.mp4
  python3 stage6.py full      # 1080x2348        -> out/stage6.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
SRC = "footage/22_sd_why.mp4"

# (from, to) in the recording's own seconds.
PIECES = [
    (14.20, 16.90),   # Soupy; the tap lands near 15.0; the card is up by 16.0; "Putting it in plain words…"
    (19.10, 24.75),   # ...still putting it in words; writing starts 19.7 and the last line is in by 23.7
]
FADE = (0.15, 0.9)    # after the last line: wait this long, then fade to black over this long
LAST_LINE = 23.67


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    size = f"{W}:{H}" if full else f"{W // 2}:{H // 2}"
    # Each piece is its own input, seeked with -ss/-to: on these recordings that lands on the
    # same frames the timings above were measured with, where the trim filter does not.
    inputs, parts, total = [], [], 0.0
    for i, (a, b) in enumerate(PIECES):
        inputs += ["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / SRC)]
        parts.append(f"[{i}]setpts=PTS-STARTPTS,fps={FPS},settb=AVTB[p{i}]")
        total += b - a
    fade_at = total - (PIECES[-1][1] - LAST_LINE) + FADE[0]
    cat = "".join(f"[p{i}]" for i in range(len(PIECES)))
    fc = (";".join(parts) + f";{cat}concat=n={len(PIECES)}:v=1:a=0,scale={size}:flags=lanczos,setsar=1,"
          f"fade=t=out:st={fade_at:.3f}:d={FADE[1]},format=yuv420p")
    out = OUT / ("stage6.mp4" if full else "stage6_draft.mp4")
    out.unlink(missing_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", fc, "-an",
                    "-t", f"{fade_at + FADE[1]:.3f}", "-c:v", "libx264", "-crf", "17", "-preset", "slow",
                    "-movflags", "+faststart", str(out)], check=True)
    print(f"{fade_at + FADE[1]:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

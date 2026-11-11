#!/usr/bin/env python3
"""Stage 2 of the final teaser: the white bloom clears straight onto the app's own painting of
Washington Square, full screen, rain falling; a beat later the app writes itself onto it
(the debug-only `-demoReveal` mode, recorded in footage/19_nyc_reveal_wipe.mp4).
  python3 stage2.py           # half-size draft  -> out/stage2_draft.mp4
  python3 stage2.py full      # 1080x2348        -> out/stage2.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30

BLOOM = (3.2, 3.6)             # tail of the ring clip (white), for the join with stage 1
XF = 0.4                       # the white clears into the painting
RAIN = 0.3                     # rain alone, after the white has cleared, before the first letter
FIRST_TEXT = 6.02              # when the type-on starts in the recording
END = 14.5                     # played at 1.7x: all in by about 10.7; fog wiped about 11.4 to 13.5; then a beat


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    seg = OUT / "s2seg"
    seg.mkdir(parents=True, exist_ok=True)
    a, b = BLOOM
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / "shots/o1_ring_to_nyc_1.mp4"), "-an",
         "-vf", f"setpts=PTS-STARTPTS,fps={FPS},scale=-2:{H}:flags=lanczos,crop={W}:{H},setsar=1,format=yuv420p",
         "-c:v", "libx264", "-crf", "14", "-t", f"{b - a:.3f}", str(seg / "bloom.mp4")])
    start = FIRST_TEXT - RAIN - XF
    run(["-ss", f"{start}", "-to", f"{END}", "-i", str(HERE / "footage/19_nyc_reveal_wipe.mp4"), "-an",
         "-vf", f"setpts=PTS-STARTPTS,fps={FPS},scale={W}:{H}:flags=lanczos,setsar=1,format=yuv420p",
         "-c:v", "libx264", "-crf", "14", "-t", f"{END - start:.3f}", str(seg / "app.mp4")])
    size = "" if full else f",scale={W // 2}:{H // 2}:flags=lanczos"
    out = OUT / ("stage2.mp4" if full else "stage2_draft.mp4")
    fc = (f"[0]fps={FPS},settb=AVTB[a];[1]fps={FPS},settb=AVTB[b];"
          f"[a][b]xfade=transition=fade:duration={XF}:offset={b - a - XF:.3f}{size},format=yuv420p")
    run(["-i", str(seg / "bloom.mp4"), "-i", str(seg / "app.mp4"), "-filter_complex", fc, "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart", str(out)])
    print(f"{b - a - XF + END - start:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

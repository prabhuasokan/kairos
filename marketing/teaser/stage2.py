#!/usr/bin/env python3
"""Stage 2 of the final teaser: out of the white bloom onto Washington Square, then the app writes
itself onto the painting (the debug-only `-demoReveal` mode, recorded in footage/16_nyc_reveal.mp4).
  python3 stage2.py           # half-size draft  -> out/stage2_draft.mp4
  python3 stage2.py full      # 1080x2348        -> out/stage2.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
MATCH = H / 1920

BLOOM = (3.2, 3.6, 1.0)        # tail of the ring clip, for the join with stage 1
LAND = (3.6, 7.0, 5.0)         # the clip settles onto the park, played fast
APP = (6.55, 13.3)             # painting alone, then the type-on (it starts near 7.5)
XF = 0.5                       # dissolve from the clip's park to the app's own painting
REVEAL = 1.3                   # ease back from the 9:16 match to the whole iPhone screen


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def clip(path, a, b, speed):
    dur = (b - a) / speed
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / "shots/o1_ring_to_nyc_1.mp4"), "-an",
         "-vf", f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale=-2:{H}:flags=lanczos,crop={W}:{H},"
                f"setsar=1,format=yuv420p",
         "-c:v", "libx264", "-crf", "14", "-t", f"{dur:.3f}", str(path)])
    return dur


def app(path):
    a, b = APP
    u = f"clip(t/{REVEAL},0,1)"
    z = f"(1+{MATCH - 1:.5f}*(1-{u}*{u}*(3-2*{u})))"
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / "footage/16_nyc_reveal.mp4"), "-an",
         "-vf", f"setpts=PTS-STARTPTS,fps={FPS},scale={W}:{H}:flags=lanczos,"
                f"scale=w='trunc({W}*{z}/2)*2':h=-2:eval=frame:flags=lanczos,crop={W}:{H},"
                f"setsar=1,format=yuv420p",
         "-c:v", "libx264", "-crf", "14", "-t", f"{b - a:.3f}", str(path)])
    return b - a


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    seg = OUT / "s2seg"
    seg.mkdir(parents=True, exist_ok=True)
    d0 = clip(seg / "bloom.mp4", *BLOOM)
    d1 = clip(seg / "land.mp4", *LAND)
    d2 = app(seg / "app.mp4")
    size = "" if full else f",scale={W // 2}:{H // 2}:flags=lanczos"
    out = OUT / ("stage2.mp4" if full else "stage2_draft.mp4")
    fc = (f"[0]fps={FPS},settb=AVTB[a];[1]fps={FPS},settb=AVTB[b];[2]fps={FPS},settb=AVTB[c];"
          f"[a][b]concat=n=2:v=1:a=0,settb=AVTB[ab];"
          f"[ab][c]xfade=transition=fade:duration={XF}:offset={d0 + d1 - XF:.3f}{size},format=yuv420p")
    run(["-i", str(seg / "bloom.mp4"), "-i", str(seg / "land.mp4"), "-i", str(seg / "app.mp4"),
         "-filter_complex", fc, "-an", "-c:v", "libx264", "-crf", "17", "-preset", "slow",
         "-movflags", "+faststart", str(out)])
    print(f"{d0 + d1 - XF + d2:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Stage 1 of the final teaser: the home screen, a tap on Kairos, the ring lights up and blooms.

The home screen is a real screenshot (frames/home_screen.png). After the tap the camera dives into
the Kairos icon until it is exactly the size and place of the icon tile that opens the Seedance
clip, dissolves into it, and the ring takes over. No new generation: it re-uses shots/o1.
  python3 stage1.py           # half-size draft  -> out/stage1_draft.mp4
  python3 stage1.py full      # 1080x2348        -> out/stage1.mp4
"""
import math
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
BG = "0x050A1A"                      # the night blue around the icon tile in the Seedance clip

# The Kairos icon on the home screen, in the screenshot's own pixels (923 x 2000).
SHOT_W, SHOT_H = 923, 2000
ICON = dict(cx=781.5, cy=1421.5, w=151)
# The icon tile in the first frame of the Seedance clip (1080 x 1920), shown centred on the canvas.
TILE = dict(cx=528, cy=954 + (H - 1920) / 2, w=976)

# The screenshot with the street address and unit number blurred, when it has been made.
HOME_SHOT = next(p for p in (HERE / "frames/home_screen_safe.png", HERE / "frames/home_screen.png") if p.exists())

HOLD = 0.8          # home screen before the dive (the tap lands at 0.45)
DIVE = 0.75         # the dive into the icon
XF = 0.3            # dissolve from the dived-in screenshot to the clip
RING = (0.0, 3.6)   # the part of the clip to play: ring lights up, blooms to white
RING_SPEED = 1.0
PUSH = 3.0          # seconds over which the clip eases from tile-size to filling the tall frame


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def ease(u):
    u = f"clip({u},0,1)"
    return f"({u}*{u}*(3-2*{u}))"


def home(path):
    """Home screen, tap ripple on the icon, then an accelerating dive into it."""
    sx, sy = W / SHOT_W, H / SHOT_H
    cx, cy, iw = ICON["cx"] * sx, ICON["cy"] * sy, ICON["w"] * sx
    S = TILE["w"] / iw
    dur = HOLD + DIVE
    u = f"clip((t-{HOLD})/{DIVE},0,1)"
    z = f"exp({math.log(S):.5f}*pow({u},2.2))"                 # exponential zoom, easing in
    k = f"(({z})-1)/{S - 1:.5f}"                               # 0..1 in step with the zoom
    px = f"({cx:.2f}+({TILE['cx'] - cx:.2f})*{k})"             # where the icon's centre sits on screen
    py = f"({cy:.2f}+({TILE['cy'] - cy:.2f})*{k})"
    dive = (f"scale=w='trunc({W}*({z})/2)*2':h='trunc({H}*({z})/2)*2':eval=frame:flags=bicubic,"
            f"crop={W}:{H}:x='{cx:.2f}*({z})-{px}':y='{cy:.2f}*({z})-{py}'")
    r = iw * 0.62
    ripple = (f"color=white:s=320x320:r={FPS},format=rgba,"
              f"geq=r=255:g=255:b=255:a='if(lte(hypot(X-160,Y-160),{r:.1f}),95,0)',"
              f"gblur=sigma=6,fade=t=in:st=0.42:d=0.08:alpha=1,fade=t=out:st=0.62:d=0.2:alpha=1")
    fc = (f"[0]scale={W}:{H}:flags=lanczos,setsar=1,fps={FPS}[bg];{ripple}[rp];"
          f"[bg][rp]overlay=x={cx - 160:.1f}:y={cy - 160:.1f}:enable='between(t,0.42,0.82)':shortest=0[h];"
          f"[h]{dive},format=yuv420p")
    run(["-loop", "1", "-t", f"{dur}", "-i", str(HOME_SHOT),
         "-filter_complex", fc, "-t", f"{dur}", "-r", f"{FPS}",
         "-c:v", "libx264", "-crf", "14", "-preset", "medium", str(path)])
    return dur


def ring(path):
    """The Seedance clip, starting at tile size on its own night blue and easing up to fill."""
    a, b = RING
    dur = (b - a) / RING_SPEED
    m = H / 1920 - 1
    s = f"(1+{m:.5f}*{ease(f't/{PUSH}')})"
    fc = (f"[0]setpts=(PTS-STARTPTS)/{RING_SPEED},fps={FPS},"
          f"scale=w='trunc(1080*{s}/2)*2':h='trunc(1920*{s}/2)*2':eval=frame:flags=lanczos[c];"
          f"color={BG}:s={W}x{H}:r={FPS}[bg];"
          f"[bg][c]overlay=x='(W-w)/2':y='(H-h)/2':eval=frame:shortest=1,format=yuv420p")
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / "shots/o1_ring_to_nyc_1.mp4"),
         "-filter_complex", fc, "-t", f"{dur:.3f}",
         "-c:v", "libx264", "-crf", "14", "-preset", "medium", str(path)])
    return dur


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    seg = OUT / "s1seg"
    seg.mkdir(parents=True, exist_ok=True)
    d0 = home(seg / "home.mp4")
    d1 = ring(seg / "ring.mp4")
    total = d0 - XF + d1
    size = "" if full else f",scale={W // 2}:{H // 2}:flags=lanczos"
    out = OUT / ("stage1.mp4" if full else "stage1_draft.mp4")
    fc = (f"[0]fps={FPS},settb=AVTB[a];[1]fps={FPS},settb=AVTB[b];"
          f"[a][b]xfade=transition=fade:duration={XF}:offset={d0 - XF:.3f},"
          f"fade=t=in:st=0:d=0.3{size},format=yuv420p")
    run(["-i", str(seg / "home.mp4"), "-i", str(seg / "ring.mp4"), "-filter_complex", fc, "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart", str(out)])
    print(f"{total:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Stage 4 of the final teaser: New York to San Diego. From the night screen that ends stage 3 the
camera pushes in and the picture dissolves up through the clouds to the sun, flies west, drops to
the blue coast and glides inland to the Mission. The app's own painting takes over there, the camera
eases back to the whole iPhone screen, and San Diego's details roll in the same way New York's did.
No new generation: shots/o2 and o3, plus footage/21_sd_reveal_dial.mp4 (`-demoReveal`).
  python3 stage4.py           # half-size draft  -> out/stage4_draft.mp4
  python3 stage4.py full      # 1080x2348        -> out/stage4.mp4
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
W, H, FPS = 1080, 2348, 30
MATCH = H / 1920                    # how far the app is pushed in to sit on a 9:16 painting

LEAD = ("footage/18_nyc_reveal_dial.mp4", 24.0, 25.0)    # a second of the 11 pm screen stage 3 ends on
CLOUDS = ("shots/o2_nyc_to_coast_1.mp4", 2.8, 10.0, 1.15)   # grey cloud, sun, cloud sea, coast
MISSION = ("shots/o3_coast_to_mission_1.mp4", 0.0, 6.0, 1.15)
SD = "footage/21_sd_reveal_dial.mp4"   # one take: the reveal here, the dial in stage 5
SD_FIRST_TEXT = 6.05                # when 82 starts to roll in, in the recording
SD_LEAD = 1.6                       # painting alone before that: dissolve, ease back, a breath
SD_END = 12.2                       # played at 1.7x: all in by about 10.7; stage 5 picks up here
PULL = (0.2, 1.2)                   # the ease back to full screen: starts, lasts
XF = dict(clouds=0.8, mission=0.4, app=0.6)


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def ease(u):
    u = f"clip({u},0,1)"
    return f"({u}*{u}*(3-2*{u}))"


def zoom(z):
    return f"scale=w='trunc({W}*({z})/2)*2':h=-2:eval=frame:flags=lanczos,crop={W}:{H}"


def enc(path, dur):
    return ["-an", "-c:v", "libx264", "-crf", "14", "-t", f"{dur:.3f}", str(path)]


def ui(path, src, a, b, z):
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src),
         "-vf", f"setpts=PTS-STARTPTS,fps={FPS},scale={W}:{H}:flags=lanczos,{zoom(z)},setsar=1,format=yuv420p",
         *enc(path, b - a)])
    return b - a


def ai(path, src, a, b, speed):
    dur = (b - a) / speed
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src),
         "-vf", f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale=-2:{H}:flags=lanczos,crop={W}:{H},setsar=1,format=yuv420p",
         *enc(path, dur)])
    return dur


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    seg = OUT / "s4seg"
    seg.mkdir(parents=True, exist_ok=True)
    m = MATCH - 1
    src, a, b = LEAD
    durs = [ui(seg / "0.mp4", src, a, b, f"1+{m:.5f}*{ease(f't/{b - a:.3f}')}"),      # push in
            ai(seg / "1.mp4", *CLOUDS),
            ai(seg / "2.mp4", *MISSION)]
    start = SD_FIRST_TEXT - SD_LEAD
    back = ease(f"(t-{PULL[0]})/{PULL[1]}")
    durs.append(ui(seg / "3.mp4", SD, start, SD_END, f"1+{m:.5f}*(1-{back})"))        # ease back
    xfs = [XF["clouds"], XF["mission"], XF["app"]]
    chain = [f"[{i}]fps={FPS},settb=AVTB[s{i}]" for i in range(4)]
    label, t = "[s0]", durs[0]
    for i, xd in enumerate(xfs, start=1):
        off = t - xd
        chain.append(f"{label}[s{i}]xfade=transition=fade:duration={xd}:offset={off:.3f}[v{i}]")
        label, t = f"[v{i}]", off + durs[i]
    size = "" if full else f"scale={W // 2}:{H // 2}:flags=lanczos,"
    chain.append(f"{label}{size}format=yuv420p[out]")
    out = OUT / ("stage4.mp4" if full else "stage4_draft.mp4")
    out.unlink(missing_ok=True)
    run([x for i in range(4) for x in ("-i", str(seg / f"{i}.mp4"))]
        + ["-filter_complex", ";".join(chain), "-map", "[out]", "-an", "-c:v", "libx264", "-crf", "17",
           "-preset", "slow", "-movflags", "+faststart", str(out)])
    print(f"{t:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

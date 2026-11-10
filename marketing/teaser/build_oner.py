#!/usr/bin/env python3
"""The one-take Kairos teaser at the iPhone's own shape: 1080x2348 @ 30 fps, no audio.

The whole iPhone screen is shown, status bar to home indicator. The Seedance journeys are 9:16 and
end on exactly the painting the app shows behind its UI (the middle 1920 rows of the screen), so at
each hand-off the app starts pushed in to match the painting, dissolves up over it, and the camera
eases back to reveal the full screen. Leaving the app, it eases in again before the next flight.
  python3 build_oner.py      # writes out/kairos_teaser_oner.mp4
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SEG = OUT / "oseg"
W, FPS = 1080, 30
H = round(2622 * W / 1206 / 2) * 2      # 2348: the screen recording at 1080 wide
MATCH = H / 1920                        # how far the app is pushed in to sit on a 9:16 painting

# xd: crossfade into this segment. reveal: ease back from MATCH to the full screen over this long.
# settle: ease in to MATCH over the segment's last this-many seconds.
TIMELINE = [
    dict(kind="ai", src="shots/o1_ring_to_nyc_1.mp4", a=0.9, b=3.6, speed=2.0),          # ring, bloom
    dict(kind="ai", src="shots/o1_ring_to_nyc_1.mp4", a=3.6, b=7.0, speed=5.0),          # land on the park
    dict(kind="ui", src="footage/13_nyc_steps.mp4", a=2.4, b=6.4, xd=0.5, reveal=1.3),    # 73°, flip to numbers
    dict(kind="ui", src="footage/13_nyc_steps.mp4", a=19.6, b=21.0, xd=0.25),             # flip back to words
    dict(kind="ui", src="footage/14_nyc_dial.mp4", a=13.7, b=19.8, xd=0.3),               # now, 2, 4, 6, 11 pm
    dict(kind="ui", src="footage/10_nyc_oner.mp4", a=63.5, b=70.0, speed=1.6, xd=0.6, settle=1.0),  # wipe
    dict(kind="ai", src="shots/o2_nyc_to_coast_1.mp4", a=0.0, b=10.0, speed=1.15, xd=0.6),
    dict(kind="ai", src="shots/o3_coast_to_mission_1.mp4", a=0.0, b=6.0, speed=1.15, xd=0.4),
    dict(kind="ui", src="footage/15_sd_night_why.mp4", a=11.8, b=21.8, xd=0.6, reveal=1.3),  # 82°, 9 pm, Why
]


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def zoom(z):
    """Scale by the expression z (of t) and crop the centre back to the frame."""
    return (f"scale=w='trunc({W}*({z})/2)*2':h=-2:eval=frame:flags=lanczos,crop={W}:{H}")


def ease(u):
    u = f"clip({u},0,1)"
    return f"({u}*{u}*(3-2*{u}))"


def segment(i, kind, src, a, b, speed=1.0, reveal=0, settle=0, **_):
    dur = (b - a) / speed
    out = SEG / f"{i:02d}.mp4"
    vf = [f"setpts=(PTS-STARTPTS)/{speed}", f"fps={FPS}"]
    if kind == "ai":
        vf.append(f"scale=-2:{H}:flags=lanczos,crop={W}:{H}")       # cover; matches the app at MATCH
    else:
        vf.append(f"scale={W}:{H}:flags=lanczos")
        m = MATCH - 1
        if reveal:
            vf.append(zoom(f"1+{m}*(1-{ease(f't/{reveal}')})"))
        if settle:
            vf.append(zoom(f"1+{m}*{ease(f'(t-{dur - settle:.3f})/{settle}')}"))
    vf += ["setsar=1", "format=yuv420p"]
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src), "-an", "-vf", ",".join(vf),
         "-c:v", "libx264", "-crf", "15", "-preset", "medium", "-t", f"{dur:.3f}", str(out)])
    return out, dur


def main():
    SEG.mkdir(parents=True, exist_ok=True)
    for old in SEG.glob("*.mp4"):
        old.unlink()
    segs = []
    for i, seg in enumerate(TIMELINE):
        path, dur = segment(i, **seg)
        segs.append((path, dur, seg.get("xd", 0)))
        print(f"{i:02d} {seg['kind']} {seg['src']} {dur:.2f}s")
    inputs = [x for p, *_ in segs for x in ("-i", str(p))]
    # Same timebase everywhere, or xfade refuses to join a concat's output.
    chain = [f"[{i}]fps={FPS},settb=AVTB[s{i}]" for i in range(len(segs))]
    label, t = "[s0]", segs[0][1]
    for i in range(1, len(segs)):
        _, dur, xd = segs[i]
        if xd:
            off = t - xd
            chain.append(f"{label}[s{i}]xfade=transition=fade:duration={xd}:offset={off:.3f}[v{i}]")
        else:
            off = t
            chain.append(f"{label}[s{i}]concat=n=2:v=1:a=0,settb=AVTB[v{i}]")
        label, t = f"[v{i}]", off + dur
    chain.append(f"{label}fade=t=in:st=0:d=0.5,fade=t=out:st={t - 1.0:.3f}:d=1.0,format=yuv420p[out]")
    run([*inputs, "-filter_complex", ";".join(chain), "-map", "[out]", "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
         str(OUT / "kairos_teaser_oner.mp4")])
    print(f"total {t:.2f}s -> out/kairos_teaser_oner.mp4")


if __name__ == "__main__":
    main()

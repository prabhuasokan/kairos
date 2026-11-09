#!/usr/bin/env python3
"""The one-take Kairos teaser: 1080x1920 (9:16) @ 30 fps, no audio.

Three Seedance journeys whose end frames are the exact painting the app shows behind its UI,
so the app's words dissolve up over an identical background instead of cutting. One slow,
steady camera drift runs across the whole film; no segment has its own push-in.
  python3 build_oner.py      # writes out/kairos_teaser_oner.mp4
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SEG = OUT / "oseg"
W, H, FPS = 1080, 1920, 30
SCALED_H = round(2622 * W / 1206 / 2) * 2
UI_Y = (SCALED_H - H) // 2          # the framing frames/k/*_app.jpg were cut to
DRIFT = 0.07                        # the whole film creeps 7% closer, start to end

# xd: crossfade into this segment. Hand-offs between a painting and the app get a long one.
TIMELINE = [
    dict(kind="ai", src="shots/o1_ring_to_nyc_1.mp4", a=0.0, b=7.0, speed=1.15),
    dict(kind="ui", src="footage/10_nyc_oner.mp4", a=2.0, b=4.4, xd=1.0),            # 73°, sticky and rainy
    dict(kind="ui", src="footage/11_nyc_flip.mp4", a=1.0, b=3.6, xd=0.35),           # the card flips to numbers
    dict(kind="ui", src="footage/10_nyc_oner.mp4", a=39.3, b=45.3, speed=2.0, xd=0.35),   # the dial scrub
    dict(kind="ui", src="footage/10_nyc_oner.mp4", a=63.5, b=70.0, speed=1.6, xd=0.35),   # the fog wipe
    dict(kind="ai", src="shots/o2_nyc_to_coast_1.mp4", a=0.0, b=10.0, speed=1.15, xd=1.0),
    dict(kind="ai", src="shots/o3_coast_to_mission_1.mp4", a=0.0, b=6.0, speed=1.15, xd=0.4),
    dict(kind="ui", src="footage/12_sd_why.mp4", a=0.0, b=2.2, xd=1.0),              # 86°, hot
    dict(kind="ui", src="footage/12_sd_why.mp4", a=2.2, b=10.0, speed=2.2, xd=0.15),  # Why writes itself
    dict(kind="ui", src="footage/12_sd_why.mp4", a=20.5, b=23.5, speed=1.5, xd=0.3),  # into the forecasters' words
]


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def segment(i, kind, src, a, b, speed=1.0, **_):
    dur = (b - a) / speed
    out = SEG / f"{i:02d}.mp4"
    base = f"setpts=(PTS-STARTPTS)/{speed},fps={FPS}"
    frame = (f"scale={W}:{H}:flags=lanczos" if kind == "ai"
             else f"scale={W}:{SCALED_H}:flags=lanczos,crop={W}:{H}:0:{UI_Y}")
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src), "-an",
         "-vf", f"{base},{frame},setsar=1,format=yuv420p",
         "-c:v", "libx264", "-crf", "15", "-preset", "medium", "-t", f"{dur:.3f}", str(out)])
    return out, dur


def main():
    SEG.mkdir(parents=True, exist_ok=True)
    segs = []
    for i, seg in enumerate(TIMELINE):
        path, dur = segment(i, **seg)
        segs.append((path, dur, seg.get("xd", 0)))
        print(f"{i:02d} {seg['kind']} {seg['src']} {dur:.2f}s")
    inputs = [x for p, *_ in segs for x in ("-i", str(p))]
    chain, label, t = [], "[0]", segs[0][1]
    for i in range(1, len(segs)):
        _, dur, xd = segs[i]
        off = t - xd
        chain.append(f"{label}[{i}]xfade=transition=fade:duration={xd}:offset={off:.3f}[v{i}]")
        label, t = f"[v{i}]", off + dur
    # One continuous camera: a slow, even creep forward across the whole film.
    drift = (f"scale=w='trunc({W}*(1+{DRIFT}*t/{t:.3f})/2)*2':h=-2:eval=frame:flags=lanczos,"
             f"crop={W}:{H}")
    chain.append(f"{label}{drift},fade=t=in:st=0:d=0.8,fade=t=out:st={t-1.0:.3f}:d=1.0,format=yuv420p[out]")
    run([*inputs, "-filter_complex", ";".join(chain), "-map", "[out]", "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
         str(OUT / "kairos_teaser_oner.mp4")])
    print(f"total {t:.2f}s -> out/kairos_teaser_oner.mp4")


if __name__ == "__main__":
    main()

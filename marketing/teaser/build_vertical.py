#!/usr/bin/env python3
"""Cut the vertical (9:16, Instagram-story) Kairos teaser: 1080x1920 @ 30 fps, no audio.

App footage fills the frame edge to edge; Seedance shots are generated at 9:16.
  python3 build_vertical.py      # writes out/kairos_teaser_vertical.mp4
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SEG = OUT / "vseg"
W, H, FPS = 1080, 1920, 30
SCALED_H = round(2622 * W / 1206 / 2) * 2      # screen recording scaled to 1080 wide
SLACK = SCALED_H - H                          # how far a full-bleed crop can slide

# kind: ai | ui (full-bleed screen; y = 0 top … 1 bottom of the crop range) | launch (screen zooms
# open from icon size over the night-blue of the icon). zoom = push-in over the segment.
TIMELINE = [
    dict(kind="ai", src="shots/v01_icon_ignite_1.mp4", a=0.0, b=4.2, speed=1.2),
    dict(kind="launch", src="footage/01_open.mp4", a=1.4, b=3.3, y=0.5, tr="fade", xd=0.2),
    dict(kind="ui", src="footage/02_units_flip.mp4", a=1.6, b=3.8, y=0.0, zoom=0.10, tr="fade", xd=0.25),
    dict(kind="ui", src="footage/02_units_flip.mp4", a=12.0, b=13.9, speed=1.1, y=1.0, zoom=0.06, tr="fade", xd=0.25),
    dict(kind="ui", src="footage/03_dial_scrub.mp4", a=29.2, b=36.7, speed=2.0, y=0.3, tr="fade", xd=0.3),
    dict(kind="ui", src="footage/06_fog_wipe_slow.mp4", a=2.0, b=8.0, speed=2.0, y=0.4, tr="fade", xd=0.3),
    dict(kind="ai", src="shots/v02_nyc_rain_clears_1.mp4", a=0.0, b=5.6, speed=1.4, tr="fade", xd=0.5),
    dict(kind="ai", src="shots/v03_nyc_to_sd_whip_1.mp4", a=0.6, b=3.6, speed=1.4, tr="fade", xd=0.2),
    dict(kind="ai", src="shots/v04_sd_cove_1.mp4", a=0.5, b=3.3, speed=1.2, tr="fade", xd=0.3),
    dict(kind="ui", src="footage/04_place_switch_sd.mp4", a=21.6, b=25.4, speed=1.5, y=0.5, tr="fade", xd=0.3),
    dict(kind="ai", src="shots/v05_sd_bluffs_1.mp4", a=1.6, b=4.6, speed=1.2, tr="fade", xd=0.4),
    dict(kind="ui", src="footage/05_fog_wipe.mp4", a=10.6, b=19.0, speed=2.6, y=0.0, tr="fade", xd=0.4),
    dict(kind="ui", src="footage/05_fog_wipe.mp4", a=29.4, b=33.0, speed=1.8, y=0.2, tr="fade", xd=0.3),
]


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def mask():
    r = 110
    inside = (f"if(gt(abs(X-{W}/2),{W}/2-{r})*gt(abs(Y-{H}/2),{H}/2-{r}),"
              f"if(lte(hypot(abs(X-{W}/2)-({W}/2-{r}),abs(Y-{H}/2)-({H}/2-{r})),{r}),255,0),255)")
    run(["-f", "lavfi", "-i", f"color=black:s={W}x{H}", "-frames:v", "1",
         "-vf", f"format=gray,geq=lum='{inside}'", str(OUT / "vmask.png")])


def push(dur, zoom):
    return (f"scale=w='{W}*(1+{zoom}*t/{dur:.3f})':h=-2:eval=frame:flags=lanczos,crop={W}:{H}")


def segment(i, kind, src, a, b, speed=1.0, y=0.5, zoom=0.04, **_):
    dur = (b - a) / speed
    out = SEG / f"{i:02d}.mp4"
    common = ["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src)]
    enc = ["-c:v", "libx264", "-crf", "16", "-preset", "medium", "-t", f"{dur:.3f}", str(out)]
    base = f"setpts=(PTS-STARTPTS)/{speed},fps={FPS}"
    if kind == "ai":
        run([*common, "-an", "-vf", f"{base},{push(dur, 0.06)},format=yuv420p", *enc])
    elif kind == "ui":
        crop = f"scale={W}:{SCALED_H}:flags=lanczos,crop={W}:{H}:0:{round(SLACK * y)}"
        run([*common, "-an", "-vf", f"{base},{crop},{push(dur, zoom)},format=yuv420p", *enc])
    else:  # launch
        crop = f"scale={W}:{SCALED_H}:flags=lanczos,crop={W}:{H}:0:{round(SLACK * y)}"
        grow = f"scale=w='max(2,trunc({W}*min(1,0.12+0.88*pow(t/0.45,0.7))/2)*2)':h=-2:eval=frame"
        fc = (f"[0]{base},{crop},format=rgba[s];[1]format=gray[m];[s][m]alphamerge,{grow}[ph];"
              f"color=0x070a1c:s={W}x{H}:r={FPS}[bg];"
              f"[bg][ph]overlay=x=(W-w)/2:y=(H-h)/2:eval=frame:shortest=1,format=yuv420p")
        run([*common, "-i", str(OUT / "vmask.png"), "-an", "-filter_complex", fc, *enc])
    return out, dur


def main():
    SEG.mkdir(parents=True, exist_ok=True)
    mask()
    segs = []
    for i, seg in enumerate(TIMELINE):
        path, dur = segment(i, **seg)
        segs.append((path, dur, seg.get("tr"), seg.get("xd", 0)))
        print(f"{i:02d} {seg['kind']} {seg['src']} {dur:.2f}s")
    inputs = [x for p, *_ in segs for x in ("-i", str(p))]
    chain, label, t = [], "[0]", segs[0][1]
    for i in range(1, len(segs)):
        _, dur, tr, xd = segs[i]
        off = t - xd
        chain.append(f"{label}[{i}]xfade=transition={tr}:duration={xd}:offset={off:.3f}[v{i}]")
        label, t = f"[v{i}]", off + dur
    chain.append(f"{label}fade=t=in:st=0:d=0.6,fade=t=out:st={t-0.8:.3f}:d=0.8,format=yuv420p[out]")
    run([*inputs, "-filter_complex", ";".join(chain), "-map", "[out]", "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
         str(OUT / "kairos_teaser_vertical.mp4")])
    print(f"total {t:.2f}s -> out/kairos_teaser_vertical.mp4")


if __name__ == "__main__":
    main()

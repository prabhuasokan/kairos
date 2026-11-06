#!/usr/bin/env python3
"""Cut the Kairos teaser: real app footage + Seedance shots, 1920x1080 @ 30 fps, no audio.

  python3 build.py            # writes out/kairos_teaser.mp4
Each segment is rendered to out/seg/NN.mp4 first, then joined with crossfades.
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SEG = OUT / "seg"
W, H, FPS = 1920, 1080, 30
PH_H = 1000                     # phone screen height on the 1080 canvas
PH_W = round(1206 * PH_H / 2622 / 2) * 2
RADIUS = 60

# kind: ai (full frame) | ui (floating phone) | launch (phone zooms open) | macro (close-up crop of the
# screen; crop = source y of a 1206x678 band). bg: blurred painting behind the phone.
NYC, SD = "out/bg_manhattan_autumn_day_rain.jpg", "out/bg_sandiego_autumn_day_clear.jpg"
TIMELINE = [
    dict(kind="ai", src="shots/01_icon_ignite_1.mp4", a=0.0, b=4.2, speed=1.2),
    dict(kind="launch", src="footage/01_open.mp4", a=1.4, b=3.3, bg=NYC, tr="fade", xd=0.2),
    dict(kind="macro", src="footage/02_units_flip.mp4", a=1.6, b=3.8, crop=330, tr="fade", xd=0.25),
    dict(kind="macro", src="footage/02_units_flip.mp4", a=12.0, b=13.9, speed=1.1, crop=1705, tr="fade", xd=0.25),
    dict(kind="ui", src="footage/03_dial_scrub.mp4", a=29.2, b=36.7, speed=2.0, bg=NYC, tr="fade", xd=0.3),
    dict(kind="ui", src="footage/06_fog_wipe_slow.mp4", a=2.0, b=8.0, speed=2.0, bg=NYC, tr="fade", xd=0.3),
    dict(kind="ai", src="shots/02_nyc_rain_clears_1.mp4", a=0.0, b=5.6, speed=1.4, tr="fade", xd=0.5),
    dict(kind="ai", src="shots/03_nyc_to_sd_whip_1.mp4", a=0.6, b=3.6, speed=1.4, tr="fade", xd=0.2),
    dict(kind="ai", src="shots/04_sd_cove_1.mp4", a=0.5, b=3.3, speed=1.2, tr="fade", xd=0.3),
    dict(kind="ui", src="footage/04_place_switch_sd.mp4", a=21.6, b=25.4, speed=1.5, bg=SD, tr="fade", xd=0.3),
    dict(kind="ai", src="shots/05_sd_bluffs_1.mp4", a=1.6, b=4.6, speed=1.2, tr="fade", xd=0.4),
    dict(kind="ui", src="footage/05_fog_wipe.mp4", a=10.6, b=19.0, speed=2.6, bg=NYC, tr="fade", xd=0.4),
    dict(kind="ui", src="footage/05_fog_wipe.mp4", a=29.4, b=33.0, speed=1.8, bg=NYC, tr="fade", xd=0.3),
]


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def masks():
    """Rounded-rect alpha for the phone screen, plus a soft shadow."""
    r, w, h = RADIUS, PH_W, PH_H
    inside = (f"if(gt(abs(X-{w}/2),{w}/2-{r})*gt(abs(Y-{h}/2),{h}/2-{r}),"
              f"if(lte(hypot(abs(X-{w}/2)-({w}/2-{r}),abs(Y-{h}/2)-({h}/2-{r})),{r}),255,0),255)")
    run(["-f", "lavfi", "-i", f"color=black:s={w}x{h}", "-frames:v", "1",
         "-vf", f"format=gray,geq=lum='{inside}'", str(OUT / "mask.png")])
    pad = 80
    run(["-i", str(OUT / "mask.png"), "-frames:v", "1",
         "-vf", f"pad={w+2*pad}:{h+2*pad}:{pad}:{pad}:black,gblur=sigma=28",
         str(OUT / "shadow.png")])


def segment(i, kind, src, a, b, speed=1.0, bg=None, crop=None, **_):
    dur = (b - a) / speed
    out = SEG / f"{i:02d}.mp4"
    common = ["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src)]
    if kind == "macro":
        vf = (f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},crop=1206:678:0:{crop},"
              f"scale=w='{W}*(1+0.05*t/{dur:.3f})':h=-2:eval=frame:flags=lanczos,"
              f"crop={W}:{H},format=yuv420p")
        run([*common, "-an", "-vf", vf, "-c:v", "libx264", "-crf", "16", "-preset", "medium",
             "-t", f"{dur:.3f}", str(out)])
    elif kind == "ai":
        # Full frame, gentle push-in across the segment.
        vf = (f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},"
              f"scale=w='{W}*(1+0.06*t/{dur:.3f})':h=-2:eval=frame:flags=lanczos,"
              f"crop={W}:{H},format=yuv420p")
        run([*common, "-an", "-vf", vf, "-c:v", "libx264", "-crf", "16", "-preset", "medium",
             "-t", f"{dur:.3f}", str(out)])
    else:
        # The phone screen floats over a blurred painting; "launch" zooms it open from icon size.
        grow = (f",scale=w='max(2,trunc({PH_W}*min(1,0.12+0.88*pow(t/0.45,0.7))/2)*2)':h=-2:eval=frame"
                if kind == "launch" else "")
        fc = (f"[0]setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale={PH_W}:{PH_H}:flags=lanczos,format=rgba[ph0];"
              f"[1]format=gray[m];[ph0][m]alphamerge{grow}[ph];"
              f"[3]scale={W}:{H},fps={FPS}[bg];"
              f"[2]format=gray[sm];"
              f"color=black:s={PH_W+160}x{PH_H+160}:r={FPS}[blk];[blk][sm]alphamerge,colorchannelmixer=aa=0.55[sh];"
              + ("[sh]nullsink;[bg]null[bg2];" if kind == "launch" else "[bg][sh]overlay=(W-w)/2:(H-h)/2+18[bg2];")
              + f"[bg2][ph]overlay=x=(W-w)/2:y=(H-h)/2:eval=frame:shortest=1,format=yuv420p")
        run([*common, "-i", str(OUT / "mask.png"), "-loop", "1", "-i", str(OUT / "shadow.png"),
             "-loop", "1", "-i", str(HERE / bg), "-an", "-filter_complex", fc,
             "-c:v", "libx264", "-crf", "16", "-preset", "medium", "-t", f"{dur:.3f}", str(out)])
    return out, dur


def main():
    SEG.mkdir(parents=True, exist_ok=True)
    masks()
    segs = []
    for i, seg in enumerate(TIMELINE):
        path, dur = segment(i, **seg)
        segs.append((path, dur, seg.get("tr"), seg.get("xd", 0)))
        print(f"{i:02d} {seg['kind']} {seg['src']} {dur:.2f}s")

    inputs, chain, t = [], [], 0.0
    for p, *_ in segs:
        inputs += ["-i", str(p)]
    label = "[0]"
    t = segs[0][1]
    for i in range(1, len(segs)):
        _, dur, tr, xd = segs[i]
        off = t - xd
        nxt = f"[v{i}]"
        chain.append(f"{label}[{i}]xfade=transition={tr}:duration={xd}:offset={off:.3f}{nxt}")
        label, t = nxt, off + dur
    total = t
    chain.append(f"{label}fade=t=in:st=0:d=0.6,fade=t=out:st={total-0.8:.3f}:d=0.8,format=yuv420p[out]")
    run([*inputs, "-filter_complex", ";".join(chain), "-map", "[out]", "-an",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-movflags", "+faststart",
         str(OUT / "kairos_teaser.mp4")])
    print(f"total {total:.2f}s -> out/kairos_teaser.mp4")


if __name__ == "__main__":
    main()

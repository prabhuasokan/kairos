#!/usr/bin/env python3
"""The 30-second cut, made from the finished stages (out/stage1..6.mp4), the end cards, and one
extra take of New York (footage/23_nyc_reveal_flip.mp4, `-demoReveal 3 -demoRevealSpeed 1.7
-demoFlip 8.4`) in which the card turns over to its numbers for a moment and back.

Each idea is shown once: tap, ring, New York in the rain, its dial, the flight, San Diego and its
dial, Why, the name. From the moment "73" lands, every section is a whole number of beats of the
music (music/take_b.m4a, about 92.7 BPM), so the cuts fall on the beat.
  python3 teaser30.py           # half-size draft -> out/kairos_teaser_30_draft.mp4
  python3 teaser30.py full      # 1080x2348       -> out/kairos_teaser_30.mp4
Both have sound. Needs the full-size stage renders (python3 stageN.py full).
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SFX = HERE / "music" / "sfx"
MUSIC = HERE / "music" / "take_b.m4a"
W, H, FPS = 1080, 2348, 30
BEAT = 0.6475                  # seconds; the Suno take's bars start every 2.59s
TOTAL = 30.0

# (stage, from, to, plays for) in the stage's own seconds; "plays for" in film seconds.
# Named sections so the sound can find its cues.
CUT = [
    ("open", [
        (1, 0.30, 1.55, 1.25),            # home screen, the tap at 0.15, the dive
        (1, 1.55, 4.47, 1.22),            # the ring lights and blooms, 2.4x
    ]),
    ("rain", [
        (2, 0.00, 1.40, 1.17),            # white clears onto Washington Square; rain alone
    ]),
    ("temp", [
        (2, 1.40, 6.15, 5 * BEAT),        # 73, the words, the card, the dial last
    ]),
    ("flip", [
        (2, 6.15, 7.65, 2 * BEAT),        # the card turns to its numbers, rests, turns back
    ]),
    ("dial", [
        # picks the dial up as it leaves Now: the two takes word their Now cards differently
        (3, 0.90, 5.70, 6 * BEAT),        # 4 pm Dreary, 6 pm Cool, 11 pm Crisp
    ]),
    ("flight", [
        (4, 0.50, 1.50, 0.50),            # the night screen lifts into cloud
        (4, 1.50, 2.60, 0.92),            # a breath on the sun
        (4, 2.60, 9.40, 1.90),            # the cloud sea, the coast, the road in, 3.6x
        (4, 9.40, 10.72, 6 * BEAT - 3.32),  # settling on the Mission
    ]),
    ("sandiego", [
        (4, 10.72, 16.97, 3 * BEAT),      # the screen pulls back and its details cascade in
        (5, 0.00, 6.88, 6 * BEAT),        # dusk, broken cloud, a foggy dawn
    ]),
    ("why", [
        (6, 0.40, 1.85, 1.115),           # the tap on Why, the card comes up
        (6, 1.85, 2.63, 0.60),            # "Putting it in plain words…"
        (6, 2.63, 6.40, 2.22),            # the explanation writes itself
        (6, 6.40, 7.47, 7 * BEAT - 3.935),  # fade to black
    ]),
]
# (card, appears, fade in, hold, fade out) in seconds after "why" ends
CARDS = [
    ("frames/end/1.png", 0.05, 0.25, 1.05, 0.25),
    ("frames/end/2.png", 1.70, 0.40, 1.00, 0.60),
]
# New York for this cut: the white bloom clearing onto the flip take, as stage 2 does it.
NYC = ("footage/23_nyc_reveal_flip.mp4", 4.95)     # the take; when "73" starts to roll in
NYC_LEAD, NYC_END, NYC_XF = 1.4, 11.4, 0.4         # painting before "73" (0.4 of it under the white)
BLOOM = ("shots/o1_ring_to_nyc_1.mp4", 3.2, 3.6)

MUSIC_IN = 10.75               # the first bar of the take's newly written part
MUSIC_UP = 0.45
MUSIC_FADE = 3.0               # the music fades out over the last this-many seconds


def run(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def new_york():
    """White clearing onto the flip take, at full size: stands in for stage 2 in this cut."""
    seg = OUT / "s30seg"
    seg.mkdir(parents=True, exist_ok=True)
    src, a, b = BLOOM
    look = f"fps={FPS},setsar=1,settb=AVTB,format=yuv420p"
    run(["-ss", f"{a}", "-to", f"{b}", "-i", str(HERE / src), "-an",
         "-vf", f"setpts=PTS-STARTPTS,scale=-2:{H}:flags=lanczos,crop={W}:{H},{look}",
         "-c:v", "libx264", "-crf", "14", "-t", f"{b - a:.3f}", str(seg / "bloom.mp4")])
    take, first = NYC
    start = first - NYC_LEAD
    run(["-ss", f"{start}", "-to", f"{NYC_END}", "-i", str(HERE / take), "-an",
         "-vf", f"setpts=PTS-STARTPTS,scale={W}:{H}:flags=lanczos,{look}",
         "-c:v", "libx264", "-crf", "14", "-t", f"{NYC_END - start:.3f}", str(seg / "app.mp4")])
    out = seg / "nyc.mp4"
    out.unlink(missing_ok=True)
    run(["-i", str(seg / "bloom.mp4"), "-i", str(seg / "app.mp4"), "-filter_complex",
         f"[0]{look}[a];[1]{look}[b];[a][b]xfade=transition=fade:duration={NYC_XF}:offset={b - a - NYC_XF:.3f},format=yuv420p",
         "-an", "-c:v", "libx264", "-crf", "14", str(out)])
    return out


def main():
    full = len(sys.argv) > 1 and sys.argv[1] == "full"
    size = f"{W}:{H}" if full else f"{W // 2}:{H // 2}"
    sources = {n: OUT / f"stage{n}.mp4" for n in range(1, 7)}
    sources[2] = new_york()

    # Picture: every piece re-timed, then joined end to end.
    chain, labels, cue, t = [], [], {}, 0.0
    for name, pieces in CUT:
        cue[name] = t
        for stage, a, b, dur in pieces:
            i = len(labels)
            chain.append(f"[{stage - 1}:v]trim={a}:{b},setpts=(PTS-STARTPTS)*{dur / (b - a):.5f},"
                         f"fps={FPS},scale={size}:flags=lanczos,setsar=1,settb=AVTB,format=yuv420p[p{i}]")
            labels.append(f"[p{i}]")
            t += dur
    cue["cards"] = t
    tail = TOTAL - t
    chain.append(f"color=black:s={size.replace(':', 'x')}:r={FPS}:d={tail:.3f},settb=AVTB,format=yuv420p[blk]")
    label = "[blk]"
    for k, (png, at, fin, hold, fout) in enumerate(CARDS):
        chain.append(f"[{6 + k}:v]fps={FPS},scale={size}:flags=lanczos,format=rgba,"
                     f"fade=t=in:st={at}:d={fin}:alpha=1,fade=t=out:st={at + fin + hold:.3f}:d={fout}:alpha=1[c{k}]")
        chain.append(f"{label}[c{k}]overlay=shortest=0:eof_action=pass,settb=AVTB,format=yuv420p[k{k}]")
        label = f"[k{k}]"
    chain.append(f"{''.join(labels)}{label}concat=n={len(labels) + 1}:v=1:a=0[v]")
    for name, at in cue.items():
        print(f"{at:6.2f}  {name}")

    # Sound. Each effect was measured when the long cut was mixed (see mix.py).
    dive, ring, bloom = 0.50, 1.25, cue["rain"] - 0.05
    rain_on, temp, dial, sky = cue["rain"] + 0.3, cue["temp"], cue["dial"], cue["flight"]
    effects = [
        # name, starts at, gain, filters
        ("whoosh_dive", dive - 0.2, 0.60, "afade=t=in:d=0.1,afade=t=out:st=1.0:d=0.5"),
        # the roar from the middle of the fire clip, rising with the ring and gone inside the white
        ("fire", ring, 0.50, f"atrim=1.3:{1.3 + bloom - ring + 0.5:.2f},asetpts=PTS-STARTPTS,"
                             f"afade=t=in:d=0.35,afade=t=out:st={bloom - ring:.2f}:d=0.5"),
        ("bloom", bloom - 0.4, 2.6, "afade=t=out:st=1.0:d=1.3"),
        # alone for a moment, then tucked under the music, gone as the dial starts
        ("rain", rain_on, 14.0, f"afade=t=in:d=0.5,"
                                f"volume='if(lt(t,{temp - rain_on:.2f}),0.9,0.9-0.55*min(1,(t-{temp - rain_on:.2f})/1.2))':eval=frame,"
                                f"afade=t=out:st={dial - rain_on - 1.2:.2f}:d=1.6"),
        # swells to a peak 1.8s in: land it as the night screen lifts into cloud
        ("whoosh_sky", sky + 0.4 - 1.8, 0.75, "afade=t=out:st=3.0:d=1.4"),
    ]
    inputs = [x for n in range(1, 7) for x in ("-i", str(sources[n]))]
    for png, *_ in CARDS:
        inputs += ["-loop", "1", "-t", f"{tail:.3f}", "-i", str(HERE / png)]
    n = 6 + len(CARDS)
    inputs += ["-ss", f"{MUSIC_IN}", "-i", str(MUSIC)]
    chain.append(f"[{n}:a]aresample=48000,afade=t=in:d={MUSIC_UP},adelay={int(temp * 1000)}:all=1,"
                 f"afade=t=out:st={TOTAL - MUSIC_FADE}:d={MUSIC_FADE},volume=0.9[m]")
    mixed = ["[m]"]
    for name, at, gain, extra in effects:
        f = SFX / f"{name}.mp3"
        if not f.exists():
            print(f"(no {name}.mp3, left out)")
            continue
        n += 1
        inputs += ["-i", str(f)]
        chain.append(f"[{n}:a]aresample=48000,aformat=channel_layouts=stereo,{extra},volume={gain},"
                     f"adelay={int(max(at, 0) * 1000)}:all=1[e{n}]")
        mixed.append(f"[e{n}]")
    chain.append(f"{''.join(mixed)}amix=inputs={len(mixed)}:normalize=0:duration=longest,"
                 f"alimiter=limit=0.89,atrim=0:{TOTAL}[a]")

    out = OUT / ("kairos_teaser_30.mp4" if full else "kairos_teaser_30_draft.mp4")
    out.unlink(missing_ok=True)       # writing over an existing render can time out here
    run([*inputs, "-filter_complex", ";".join(chain), "-map", "[v]", "-map", "[a]", "-t", f"{TOTAL}",
         "-c:v", "libx264", "-crf", "17", "-preset", "slow" if full else "veryfast", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", str(out)])
    print(f"{TOTAL:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

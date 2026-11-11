#!/usr/bin/env python3
"""Lay the soundtrack and sound effects under the finished teaser.

Picture: out/kairos_teaser_final.mp4 (silent). Sound:
  - whoosh, fire and a bloom over the opening, then rain over Washington Square
    (music/sfx/*.mp3, made by sfx.py; any that are missing are simply left out)
  - the music (music/take_b.m4a, the Suno take) comes in as "73" starts to roll in, from the first
    bar of its newly written part, fades up quickly to full, and fades out with the last card
Writes out/kairos_teaser_final_sound.mp4.   python3 mix.py
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SFX = HERE / "music" / "sfx"
FILM = OUT / "kairos_teaser_final.mp4"
MUSIC = HERE / "music" / "take_b.m4a"

# Moments in the film, in seconds.
DIVE = 0.80            # the camera dives into the icon
RING = 1.30            # the ring starts to glow
BLOOM = 4.35           # white-out
RAIN_ON = 4.55         # Washington Square appears
TEMP = 5.85            # "73" starts to roll in: the beat lands here
DIAL = 13.83           # New York's dial takes over; the rain has been wiped
CLOUDS = 20.0          # the picture lifts through the clouds
LAST_FADE = 60.07      # "Kairos" starts fading

MUSIC_IN = 10.75       # where to enter the Suno take: the first bar after the part kept from the upload
MUSIC_UP = 0.45        # seconds for the music to reach full volume
MUSIC_OUT = (58.4, 3.4)   # starts fading, lasts

# name: (starts at, gain, extra filters). Times are film seconds. Each clip was measured first:
# where it peaks and how loud it is decide where it starts and how much it is turned up or down.
EFFECTS = {
    # peaks 0.6s in: land that mid-dive
    "whoosh_dive": (DIVE - 0.2, 0.60, "afade=t=in:d=0.1,afade=t=out:st=1.2:d=0.5"),
    # a spark at 0, then the roar builds from 1.3s and is full from 1.8s to 3s: spark as the ring
    # first glows, full roar into the bloom, gone inside the white
    "fire": (RING - 0.05, 0.50, f"afade=t=in:d=0.05,afade=t=out:st={BLOOM - RING + 0.15:.2f}:d=0.8"),
    # the same roar, quietly and early, so the fire grows from the first glow instead of
    # leaving a silent second between the spark and the roar
    "fire_bed": (RING + 0.2, 0.16, "atrim=1.8:3.4,asetpts=PTS-STARTPTS,afade=t=in:d=0.9,afade=t=out:st=1.2:d=0.4", "fire"),
    # a short bright burst that peaks 0.4s in: land it on the white-out
    "bloom": (BLOOM - 0.4, 2.6, "afade=t=out:st=1.2:d=1.5"),
    # recorded very quiet, so turned well up. Alone for a moment, then tucked under the music
    # until the glass is wiped.
    "rain": (RAIN_ON, 14.0, f"afade=t=in:d=0.7,"
                            f"volume='if(lt(t,{TEMP - RAIN_ON:.2f}),0.9,0.9-0.55*min(1,(t-{TEMP - RAIN_ON:.2f})/1.2))':eval=frame,"
                            f"afade=t=out:st={DIAL - RAIN_ON - 1.4:.2f}:d=2.2"),
    # swells to a peak 1.8s in: land that as the night screen dissolves into cloud
    "whoosh_sky": (CLOUDS + 0.4 - 1.8, 0.75, "afade=t=out:st=3.2:d=1.4"),
}


def main():
    dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                                str(FILM)], capture_output=True, text=True).stdout)
    inputs = ["-i", str(FILM), "-ss", f"{MUSIC_IN}", "-i", str(MUSIC)]
    chain = [f"[1:a]aresample=48000,afade=t=in:d={MUSIC_UP},adelay={int(TEMP * 1000)}:all=1,"
             f"afade=t=out:st={MUSIC_OUT[0]}:d={MUSIC_OUT[1]},volume=0.9[m]"]
    mixed, n = ["[m]"], 2
    for name, (at, gain, extra, *source) in EFFECTS.items():
        f = SFX / f"{source[0] if source else name}.mp3"
        if not f.exists():
            print(f"(no {name}.mp3 yet, left out)")
            continue
        inputs += ["-i", str(f)]
        chain.append(f"[{n}:a]aresample=48000,aformat=channel_layouts=stereo,{extra},volume={gain},"
                     f"adelay={int(max(at, 0) * 1000)}:all=1[e{n}]")
        mixed.append(f"[e{n}]")
        n += 1
    chain.append(f"{''.join(mixed)}amix=inputs={len(mixed)}:normalize=0:duration=longest,"
                 f"alimiter=limit=0.89,atrim=0:{dur:.3f}[a]")
    out = OUT / "kairos_teaser_final_sound.mp4"
    out.unlink(missing_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", ";".join(chain),
                    "-map", "0:v", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "256k",
                    "-t", f"{dur:.3f}", "-movflags", "+faststart", str(out)], check=True)
    print(f"{dur:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

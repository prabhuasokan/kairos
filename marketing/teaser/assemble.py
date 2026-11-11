#!/usr/bin/env python3
"""Join the seven finished stages into the final teaser: out/kairos_teaser_final.mp4 (1080x2348).

Render the stages first (python3 stageN.py full). The joins:
  1 > 2   stage 2 opens on the last 0.4s of stage 1's bloom, so stage 1 is cut that much short
  2 > 3   a short dissolve: the wiped glass fogs over again as the dial takes over
  3 > 4   straight on: stage 4 opens on the same 11 pm screen and pushes in
  4 > 5   straight on: one continuous recording
  5 > 6   a short dissolve between two takes of the same foggy dawn
  6 > 7   straight on: black to black
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
FPS = 30
TRIM_END = {1: 0.4}                 # seconds dropped from the end of a stage
DISSOLVE = {3: 0.5, 6: 0.3}         # dissolve INTO this stage, in seconds; others cut straight


def length(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                 "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout)


def main():
    files = [OUT / f"stage{i}.mp4" for i in range(1, 8)]
    durs = [length(f) - TRIM_END.get(i, 0) for i, f in enumerate(files, start=1)]
    chain = [f"[{i}]trim=0:{d:.3f},setpts=PTS-STARTPTS,fps={FPS},settb=AVTB,format=yuv420p[s{i}]"
             for i, d in enumerate(durs)]
    label, t = "[s0]", durs[0]
    for i in range(1, 7):
        xd = DISSOLVE.get(i + 1, 0)
        if xd:
            chain.append(f"{label}[s{i}]xfade=transition=fade:duration={xd}:offset={t - xd:.3f}[v{i}]")
            t += durs[i] - xd
        else:
            chain.append(f"{label}[s{i}]concat=n=2:v=1:a=0,settb=AVTB[v{i}]")
            t += durs[i]
        label = f"[v{i}]"
        print(f"stage {i + 1} starts at {t - durs[i] + (0 if not xd else 0):.2f}s")
    out = OUT / "kairos_teaser_final.mp4"
    out.unlink(missing_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", *[x for f in files for x in ("-i", str(f))],
                    "-filter_complex", ";".join(chain), "-map", label, "-an", "-c:v", "libx264",
                    "-crf", "17", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                    str(out)], check=True)
    print(f"total {t:.2f}s -> {out.relative_to(HERE)}")


if __name__ == "__main__":
    main()

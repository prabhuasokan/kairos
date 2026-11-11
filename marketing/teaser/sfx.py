#!/usr/bin/env python3
"""Generate the teaser's sound effects with ElevenLabs sound effects on fal.

Each effect in SOUNDS is described in words; the results land in music/sfx/<name>.mp3.
Needs FAL_KEY in the environment; run_sfx.sh asks for it and never stores it.
  ./run_sfx.sh              # every effect not made yet
  ./run_sfx.sh rain fire    # just these (again)
"""
import json, os, sys, time, urllib.request, urllib.error
from pathlib import Path

MODEL = "fal-ai/elevenlabs/sound-effects/v2"
HERE = Path(__file__).resolve().parent
OUT = HERE / "music" / "sfx"
KEY = os.environ.get("FAL_KEY", "").strip()

# name: (seconds, how closely to follow the words 0..1, description)
SOUNDS = {
    "whoosh_dive": (2.0, 0.5, "A soft cinematic whoosh rushing forward, a clean airy swoosh passing close, "
                               "smooth and short, no music, no voices"),
    "fire": (6.0, 0.5, "A ring of fire igniting: a soft ignition, then warm crackling flames that steadily build "
                       "into a rising, glowing roar, cinematic, close, no music, no voices"),
    "bloom": (4.0, 0.5, "A bright cinematic whoosh bursting open into a wide airy shimmer, like light flooding "
                        "everything, a soft deep impact that dissolves into air, no music, no voices"),
    "rain": (14.0, 0.6, "Gentle steady rain falling on stone pavement and leaves in a quiet city park, soft, "
                        "close and calm, even throughout, no thunder, no traffic, no music, no voices"),
    "whoosh_sky": (5.0, 0.5, "A long soft whoosh of wind as if rising quickly up through clouds into open sky, "
                              "wide and airy, swelling then fading, no music, no voices"),
}


def call(method, url, body=None):
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Key {KEY}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def make(name):
    seconds, follow, text = SOUNDS[name]
    try:
        job = call("POST", f"https://queue.fal.run/{MODEL}",
                   {"text": text, "duration_seconds": seconds, "prompt_influence": follow})
        while True:
            time.sleep(3)
            s = call("GET", job["status_url"])
            if s.get("status") == "COMPLETED":
                break
            if s.get("status") not in ("IN_QUEUE", "IN_PROGRESS"):
                return f"{name}: unexpected status {s}"
        result = call("GET", job["response_url"])
        urllib.request.urlretrieve(result["audio"]["url"], OUT / f"{name}.mp3")
        return f"{name}: saved ({seconds:g}s)"
    except urllib.error.HTTPError as e:
        return f"{name}: HTTP {e.code} {e.read().decode()[:300]}"
    except Exception as e:
        return f"{name}: {e}"


def main():
    if not KEY:
        sys.exit("FAL_KEY is not set. Run ./run_sfx.sh instead.")
    OUT.mkdir(parents=True, exist_ok=True)
    asked = sys.argv[1:]
    names = asked or [n for n in SOUNDS if not (OUT / f"{n}.mp3").exists()]
    for n in names:
        if n not in SOUNDS:
            print(f"{n}: no such effect"); continue
        print(make(n), flush=True)
    print("done")


if __name__ == "__main__":
    main()

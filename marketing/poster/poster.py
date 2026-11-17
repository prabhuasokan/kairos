#!/usr/bin/env python3
"""Paint wordless Kairos poster concepts for an Instagram story (9:16) with Nano Banana Pro on fal.

Every concept is given the app icon (art/icon/kairos-icon-1024.png) as its reference, so the ring,
the sunburst and the colours stay the logo's own. Results land in out/<name>.png.
Needs FAL_KEY in the environment; run_poster.sh asks for it and never stores it.
  ./run_poster.sh                 # every concept not made yet
  ./run_poster.sh window glass    # just these (again)
"""
import base64, json, os, sys, time, urllib.request, urllib.error
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

MODEL = "fal-ai/nano-banana-pro/edit"
HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
ICON = HERE.parents[1] / "art" / "icon" / "kairos-icon-1024.png"
KEY = os.environ.get("FAL_KEY", "").strip()

STYLE = ("Use the attached image as the exact style, palette and subject reference: the same thin luminous "
         "golden ring like a crescent eclipse, the same brilliant starburst sun on its upper left edge, the same "
         "deep indigo and ultramarine night sky with fine stars, the same billowing clouds lit orange, coral and "
         "pink from below. Painterly, luminous, cinematic anime-background quality, rich and clean, not "
         "photographic. Tall vertical 9:16 poster composition. Absolutely no text, no letters, no numbers, no "
         "logos, no watermark, no frame, no rounded corners, no phone or device: the painting fills the whole "
         "image edge to edge.")

CONCEPTS = {
    # The ring as a doorway between two weathers.
    "window": "A poster painting. The golden ring is enormous, far larger than the frame is wide, so its arc "
              "sweeps in from the top, curves down the left side and leaves through the bottom, with the "
              "starburst sun blazing where the arc crosses the upper left. Inside the ring: a perfectly clear, "
              "still, star-filled indigo night. Outside the ring: towering storm clouds lit coral and gold, and "
              "long fine streaks of rain falling at a slight slant, every drop catching the sun's gold light. "
              "The rain stops exactly at the ring's edge. Calm open sky in the lower right third.",
    # A sun-shower over a wet street, the ring mirrored in the water.
    "sunshower": "A poster painting seen from street level looking up and out. High in the upper third hangs the "
                 "golden ring with its starburst sun, above layered sunset clouds. A sun-shower is falling: "
                 "thousands of fine raindrops lit gold and white against the indigo sky, soft and sparkling, "
                 "not gloomy. The lower third is a rain-slick stone pavement that mirrors the whole sky: the "
                 "ring appears again, upside down and rippled, with small concentric raindrop rings spreading "
                 "across its reflection. Quiet, empty, no people, no buildings.",
    # The app's own gesture: fog on glass, wiped clear.
    "glass": "A poster painting of the golden ring and its starburst sun in the indigo sunset sky, seen through "
             "a tall window pane covered in rain. Most of the glass is misted and beaded with raindrops and "
             "running rivulets that blur the sky into soft glowing colour, each bead holding a tiny upside-down "
             "golden ring. One broad curved swipe across the middle has been wiped clear by a hand, and through "
             "it the ring, the sun and the clouds are razor sharp and brilliant. No hand visible.",
    # Day on one side, rain and night on the other, the ring as the hinge.
    "crescent": "A poster painting. Only the bright left half of the golden ring is in view, cropped huge so it "
                "becomes one sweeping golden crescent running from the top edge to the bottom edge, with the "
                "starburst sun on it a third of the way down. To the left of the crescent: warm radiant evening, "
                "sunbeams fanning through orange and pink clouds. To the right, inside the curve: deep blue "
                "night, stars above, and below them soft silver-blue rain falling into dark clouds. The crescent "
                "is the hinge between the two weathers.",
}


def call(method, url, body=None):
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Key {KEY}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.load(r)


def make(name, icon):
    try:
        job = call("POST", f"https://queue.fal.run/{MODEL}",
                   {"prompt": f"{CONCEPTS[name]} {STYLE}", "image_urls": [icon], "aspect_ratio": "9:16",
                    "resolution": "2K", "num_images": 1, "output_format": "png"})
        while True:
            time.sleep(4)
            s = call("GET", job["status_url"])
            if s.get("status") == "COMPLETED":
                break
            if s.get("status") not in ("IN_QUEUE", "IN_PROGRESS"):
                return f"{name}: unexpected status {s}"
        result = call("GET", job["response_url"])
        urllib.request.urlretrieve(result["images"][0]["url"], OUT / f"{name}.png")
        return f"{name}: saved"
    except urllib.error.HTTPError as e:
        return f"{name}: HTTP {e.code} {e.read().decode()[:300]}"
    except Exception as e:
        return f"{name}: {e}"


def main():
    if not KEY:
        sys.exit("No FAL_KEY. Run ./run_poster.sh instead.")
    asked = sys.argv[1:]
    unknown = [n for n in asked if n not in CONCEPTS]
    if unknown:
        sys.exit(f"Unknown: {', '.join(unknown)}. Choose from: {', '.join(CONCEPTS)}")
    OUT.mkdir(exist_ok=True)
    names = asked or [n for n in CONCEPTS if not (OUT / f"{n}.png").exists()]
    if not names:
        sys.exit("Every concept is already painted. Name one to redo it.")
    icon = "data:image/png;base64," + base64.b64encode(ICON.read_bytes()).decode()
    print(f"Painting {len(names)}: {', '.join(names)} (about a minute)")
    with ThreadPoolExecutor(len(names)) as pool:
        for line in pool.map(lambda n: make(n, icon), names):
            print(" ", line)
    print("Done. Tell Claude.")


if __name__ == "__main__":
    main()

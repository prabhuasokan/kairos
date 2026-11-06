#!/usr/bin/env python3
"""Generate the teaser's cinematic shots with Seedance 2.0 on fal.

Reads shots.json, sends each shot (start frame, optional end frame, prompt) to fal's queue,
and saves the MP4s to shots/<id>_<n>.mp4. Needs FAL_KEY in the environment; run.sh asks for it.

  python3 seedance.py                 # every shot, 720p drafts
  python3 seedance.py 02 04           # only shots whose id starts with these
  RES=1080p python3 seedance.py 02    # a final
"""
import base64, json, os, sys, time, urllib.request, urllib.error
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

MODEL = "bytedance/seedance-2.0/image-to-video"
HERE = Path(__file__).resolve().parent
OUT = HERE / "shots"
RES = os.environ.get("RES", "720p")
KEY = os.environ.get("FAL_KEY", "").strip()


def data_uri(path):
    return "data:image/jpeg;base64," + base64.b64encode((HERE / path).read_bytes()).decode()


def call(method, url, body=None):
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Key {KEY}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def run(shot):
    args = {"prompt": shot["prompt"], "image_url": data_uri(shot["start"]), "resolution": RES,
            "duration": shot.get("duration", "5"), "aspect_ratio": shot.get("aspect", "16:9"), "generate_audio": False}
    if shot.get("end"):
        args["end_image_url"] = data_uri(shot["end"])
    try:
        job = call("POST", f"https://queue.fal.run/{MODEL}", args)
        while True:
            time.sleep(6)
            s = call("GET", job["status_url"])
            if s.get("status") == "COMPLETED":
                break
            if s.get("status") not in ("IN_QUEUE", "IN_PROGRESS"):
                return f"{shot['id']}: unexpected status {s}"
        result = call("GET", job["response_url"])
        n = 1
        while (OUT / f"{shot['id']}_{n}.mp4").exists():
            n += 1
        dest = OUT / f"{shot['id']}_{n}.mp4"
        urllib.request.urlretrieve(result["video"]["url"], dest)
        return f"{shot['id']}: saved {dest.name} (seed {result.get('seed')})"
    except urllib.error.HTTPError as e:
        return f"{shot['id']}: HTTP {e.code} {e.read().decode()[:300]}"
    except Exception as e:
        return f"{shot['id']}: {e}"


def main():
    if not KEY:
        sys.exit("FAL_KEY is not set. Run ./run.sh, which asks for it.")
    OUT.mkdir(exist_ok=True)
    shots = json.loads((HERE / os.environ.get("SHOTS", "shots.json")).read_text())
    if sys.argv[1:]:
        shots = [s for s in shots if any(s["id"].startswith(p) for p in sys.argv[1:])]
    secs = sum(int(s.get("duration", 5)) for s in shots)
    rate = 0.3034 if RES == "720p" else 0.682
    print(f"{len(shots)} shots, {secs}s at {RES}, about ${secs * rate:.2f}")
    with ThreadPoolExecutor(max_workers=3) as pool:
        for line in pool.map(run, shots):
            print(line, flush=True)


if __name__ == "__main__":
    main()

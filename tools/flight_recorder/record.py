"""Saves the flight numbers War Thunder shows on its own local web page (127.0.0.1:8111).

Only reads that page. Every field is saved as it comes, one JSON line per sample, because the
fields differ per aircraft. Closing the window at any time is safe: each line is written at once.
"""
import json
import os
import sys
import time
import urllib.request
from datetime import datetime
from pathlib import Path

PAGE = "http://127.0.0.1:8111"
FOLDER = Path(__file__).parent / "recordings"
INTERVAL = 0.05
# What tuning needs. Names are from memory of the page, so a missing one is reported, not fatal.
WANTED = ["H, m", "TAS, km/h", "M", "AoA, deg", "Ny", "Vy, m/s", "Wx, deg/s", "throttle 1, %", "Mfuel, kg"]

# No proxy: the page is on this PC.
_opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def read(page, name):
    """One reply as a dict, or None when War Thunder is not answering."""
    try:
        with _opener.open(f"{page}/{name}", timeout=1) as reply:
            data = json.loads(reply.read().decode("utf-8", "replace"))
            return data if isinstance(data, dict) else None
    except (OSError, ValueError):
        return None


def beep(pitch):
    if os.name == "nt":
        import winsound
        winsound.Beep(pitch, 200)


def record(page=PAGE, folder=FOLDER, seconds=float("inf"), sound=beep):
    """Records whenever an aircraft is flying, until seconds have passed. Returns the file, or None."""
    start = time.monotonic()
    out = path = None
    flying = None
    samples = 0
    shown = -1.0
    try:
        while (now := time.monotonic() - start) < seconds:
            state = read(page, "state")
            if not state or not state.get("valid"):
                if flying is not False:
                    if flying:
                        sound(500)
                    print("\nWaiting for you to be in the air in War Thunder...")
                flying = False
                time.sleep(0.5)
                continue
            if out is None:
                folder.mkdir(parents=True, exist_ok=True)
                path = folder / f"flight_{datetime.now():%Y-%m-%d_%H-%M-%S}.jsonl"
                out = path.open("x", encoding="utf-8", buffering=1)
            if not flying:
                flying = True
                sound(1000)
                print(f"\nRECORDING to {path.name}")
                missing = [name for name in WANTED if name not in state]
                if missing:
                    print("Not reported for this aircraft:", "; ".join(missing))
            line = {"t": round(now, 3), "state": state, "indicators": read(page, "indicators")}
            out.write(json.dumps(line, ensure_ascii=False) + "\n")
            samples += 1
            if now - shown >= 1.0:
                shown = now
                print(f"\r  {samples} samples   {state.get('TAS, km/h', '?')} km/h   {state.get('H, m', '?')} m"
                      f"   {state.get('Ny', '?')} g      ", end="", flush=True)
            time.sleep(max(0.0, INTERVAL - (time.monotonic() - start - now)))
    except KeyboardInterrupt:
        pass
    finally:
        if out:
            out.close()
            print(f"\nSaved {samples} samples in {path}")
    return path


if __name__ == "__main__":
    print("War Thunder flight recorder. Close this window when you have finished flying.")
    sys.exit(0 if record() else 1)

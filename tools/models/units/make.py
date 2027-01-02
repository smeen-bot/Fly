"""Builds, paints and hands to the game the vehicles and aircraft. See build.py. Run from the project's folder: python tools/models/units/make.py [name ...]
Needs Blender and uv; GODOT and BLENDER in the environment say where else they are."""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[2]
BLENDER = os.environ.get("BLENDER", "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe")
GODOT = os.environ.get("GODOT", "C:/Users/andre/OneDrive/Desktop/Godot/Godot.exe.exe")
NAMES = ["tank", "ifv", "bmp2md", "btr82a", "leopard2a4no", "strv122", "cv9030n", "cv9040", "tunguska", "pantsir", "tor", "nasams", "mig29", "tu95", "tu95_propeller", "tu95_tail_guns"]


def run(*command):
    got = subprocess.run([str(c) for c in command], cwd=GAME, capture_output=True, text=True, encoding="utf-8", errors="replace")
    text = got.stdout + got.stderr
    print("\n".join(line for line in text.splitlines() if line.startswith(("BUILT", "PAINTED", "SAVED", "ERROR", "SCRIPT ERROR"))), flush=True)
    if got.returncode:
        sys.exit(text[-3000:])


def one(name):
    run(BLENDER, "--background", "--factory-startup", "--python-exit-code", 1, "--python", HERE / "build.py", "--", name)
    run("uv", "run", "--with", "numpy", "--with", "pillow", "--with", "scipy", "python", HERE / "paint.py", name)


if __name__ == "__main__":
    wanted = sys.argv[1:] or NAMES
    (HERE / "out").mkdir(exist_ok=True)
    run(GODOT, "--headless", "--path", GAME, "-s", "res://tools/models/units/svg.gd")
    with ThreadPoolExecutor(3) as pool:
        list(pool.map(one, wanted))
    run(GODOT, "--headless", "--path", GAME, "--import")
    run(GODOT, "--headless", "--path", GAME, "-s", "res://tools/models/units/to_game.gd", "--", *wanted)

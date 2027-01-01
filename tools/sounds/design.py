"""Sounds for Nordisk luftmakt, designed for sfx-skill (MIT, github.com/owoevan-dev/sfx-skill, commit c28bc08, run outside the game).

SFX = that repo's skills/sound-effects/scripts folder, with its requirements.txt installed.
  python design.py SFX project.json
  python SFX/sfx.py render project.json --output render
  python SFX/sfx.py export render --target godot --output export
Then copy export/sfx/*.wav to assets/sounds. render/audition.html plays them all.
"""
import sys

sys.path.insert(0, sys.argv[1])
from sfxkit import bp, crack, hp, lp, noise, rumble, save, sound, thump, tone  # noqa: E402

LOOP = 6.0


def loop(sid, notes, layers, **extra):
    return sound(sid, 'ambience', notes, layers, use='loop', loop={'seconds': LOOP}, variants=1, **extra)


def rough(layer, hz, depth):
    return {**layer, 'tremolo': {'rate_hz': hz, 'depth': depth}}


def gun(sid, notes, rate, weight):
    """A gun loop: every round is a pulse at the firing rate, with noise beating in time with it."""
    return loop(sid, notes, [
        {**tone(0, LOOP, rate, 'saw', gain=-6, filt=lp(2600)), 'drive': 0.8},
        tone(0, LOOP, rate * 2, 'pulse', gain=-13, filt=bp(1100, 0.5)),
        rough(noise(0, LOOP, 'white', gain=2, filt=bp(1500, 0.5)), rate, 0.9),
        rough(noise(0, LOOP, 'brown', gain=weight, filt=lp(260)), rate, 0.8),
    ], chain={'eq': {'low_cut_hz': 60, 'low_shelf': {'hz': 200, 'gain_db': -5}},
              'saturation': {'drive': 0.5, 'mix': 0.6}}, trim_db=-3)


save(sys.argv[2], 'Nordisk luftmakt', [
    loop('engine', 'Jet engine at a distance: a broad roar under a thin turbine whine.', [
        noise(0, LOOP, 'brown', gain=-5, filt=lp(420)),
        noise(0, LOOP, 'pink', gain=-3, filt=bp(900, 0.5)),
        noise(0, LOOP, 'white', gain=-18, filt=hp(3500)),
        rough(tone(0, LOOP, 2150, gain=-24), 7, 0.25),
        rough(tone(0, LOOP, 3240, gain=-28), 11, 0.3),
        tone(0, LOOP, 96, 'saw', gain=-20, filt=lp(400)),
    ], chain={'eq': {'low_cut_hz': 45}}, trim_db=-6),
    loop('afterburner', 'Afterburner: heavy, steady low roar.', [
        noise(0, LOOP, 'brown', gain=0, filt=lp(170)),
        noise(0, LOOP, 'brown', gain=0, filt=lp(700)),
        {**noise(0, LOOP, 'pink', gain=0, filt=bp(1300, 0.5)), 'drive': 0.8},
    ], chain={'eq': {'low_cut_hz': 35}}, trim_db=-4),
    loop('scrape', 'Metal dragged over a runway: a harsh grinding rush with a few screeching tones in it.', [
        rough({**noise(0, LOOP, 'white', gain=-4, filt=bp(2300, 0.6)), 'drive': 0.7}, 31, 0.5),
        rough(noise(0, LOOP, 'pink', gain=-2, filt=bp(700, 0.6)), 17, 0.45),
        rough(noise(0, LOOP, 'brown', gain=-3, filt=lp(240)), 9, 0.4),
        rough(tone(0, LOOP, 1370, 'saw', gain=-22, filt=bp(2600, 0.7)), 13, 0.7),
        rough(tone(0, LOOP, 2210, 'saw', gain=-25, filt=bp(3400, 0.7)), 23, 0.8),
    ], chain={'eq': {'low_cut_hz': 50}, 'saturation': {'drive': 0.5, 'mix': 0.5}}, trim_db=-4),
    gun('gun_vulcan', 'M61 Vulcan, 100 rounds a second: heard as one low tearing buzz.', 100, -4),
    gun('gun_gsh301', 'GSh-301, 25 rounds a second: slower, each round almost separate.', 25, 0),
    loop('seeker_search', 'Missile seeker with nothing in view: a low, uneven growl.', [
        rough(tone(0, LOOP, 145, 'saw', gain=-8, filt=bp(520, 0.8)), 19, 0.55),
        rough(noise(0, LOOP, 'pink', gain=-10, filt=bp(700, 0.7)), 19, 0.6),
    ], trim_db=-8),
    loop('seeker_lock', 'Missile seeker locked: the growl turns into a high, steady warble.', [
        rough(tone(0, LOOP, 860, 'saw', gain=-10, filt=bp(1500, 0.8)), 27, 0.45),
        rough(tone(0, LOOP, 1290, gain=-14), 27, 0.3),
    ], trim_db=-8),
    loop('missile_warning', 'Missile approach warning: fast hard beeps.', [
        rough(tone(0, LOOP, 1750, 'pulse', gain=-10, filt=lp(5000)), 6, 1.0),
    ], trim_db=-8),
    sound('missile_launch', 'impact', 'A missile leaving the rail: a crack, then a tearing rush that fades away.', [
        crack(0, gain=-6, cutoff=2200, length=0.01),
        noise(0, 3.2, 'white', env=[[0, 0], [0.03, 1], [0.5, 0.6], [3.2, 0]], gain=0,
              filt=bp([[0, 2600], [0.6, 1300], [3.2, 450]], 0.5)),
        noise(0, 3.0, 'brown', env=[[0, 0], [0.04, 1], [0.8, 0.5], [3.0, 0]], gain=0, filt=lp(500)),
    ], chain={'saturation': {'drive': 0.4, 'mix': 0.5}}, variants=1),
    sound('flare', 'impact', 'A flare leaving its box: a dull thump and a short fizz.', [
        thump(0, 160, 70, 0.14, gain=-6),
        noise(0.01, 0.5, 'white', env=[[0, 0], [0.02, 0.6], [0.5, 0]], gain=-10, filt=bp(3000, 0.6)),
    ], variants=1, trim_db=-8),
    sound('explosion', 'impact', 'Aircraft exploding or hitting the ground: a crack, a burst and a long rolling rumble.', [
        crack(0, gain=-4, cutoff=1800, length=0.012),
        noise(0, 1.4, 'white', env=[[0, 0], [0.006, 1], [0.18, 0.45], [1.4, 0]], gain=4,
              filt=lp([[0, 9000], [0.3, 2200], [1.4, 400]])),
        thump(0.004, 105, 38, 0.9, gain=-4, glide=0.25),
        rumble(0.02, 320, 3.6, gain=-1, attack=0.04),
        noise(0.15, 2.6, 'pink', env=[[0, 0], [0.15, 0.6], [0.6, 0.35], [2.6, 0]], gain=-3, filt=bp(700, 0.6)),
    ], chain={'saturation': {'drive': 0.45, 'mix': 0.6}, 'room': {'size': 2.6, 'decay': 2.2, 'mix': 0.2}},
        variants=3, vary={'pitch_cents': 200, 'time_pct': 8, 'gain_db': 1.0}, crackle=True),
])

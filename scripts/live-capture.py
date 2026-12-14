#!/usr/bin/env python3
"""Live captures of the open panel from the real app, real Liquid Glass.

Snapshots (ImageRenderer) never draw glass, the key/active look or glass
z-order, so visual changes to the panel are checked here: the --bench build
is launched once per look with its own empty data dir, opened on a tab by
code (no clicks), and the top of the screen is captured with screencapture.

The user's screen is in use while this runs, so it
  - says so first (a dialog with Cancel; starts by itself after 10 s),
  - waits until the keyboard and mouse have been still for 2 s before each
    shot, and retakes a shot if they were touched while it was taken
    (HIDIdleTime from ioreg, no permission needed),
  - quits a running LiteNotch first and starts that same copy again after.

    scripts/live-capture.py --out /tmp/shots                       # 8 looks x home
    scripts/live-capture.py --tabs home clipboard --label after --out DIR
    scripts/live-capture.py --tabs toast --out DIR                  # a banner, panel closed
    scripts/live-capture.py --styles island --materials glass --no-warn ...
"""
import argparse, itertools, json, os, shutil, subprocess, sys, tempfile, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUNDLE_ID = "dev.litenotch.app"
SHOT_W, SHOT_H = 660, 340  # points: the open panel and its tab bar


def sh(*cmd, check=False):
    return subprocess.run(cmd, capture_output=True, text=True, check=check).stdout.strip()


def idle_secs():
    for line in sh("ioreg", "-c", "IOHIDSystem").splitlines():
        if "HIDIdleTime" in line:
            return int(line.split()[-1]) / 1e9
    return 1e9


def wait_still(secs=2.0, give_up=90):
    start = time.time()
    told = False
    while idle_secs() < secs:
        if not told:
            print("  waiting for keyboard and mouse to be still...", flush=True)
            told = True
        if time.time() - start > give_up:
            sys.exit("gave up: the keyboard or mouse kept being used")
        time.sleep(0.5)


def warn(total):
    script = (
        f'display dialog "LiteNotch is about to take {total} screenshots of the top of '
        f'your screen (about {total * 6 // 60 + 1} min).\\n\\nPlease don\'t touch the mouse or keyboard '
        'until the \\"Done\\" notification. Shots taken while you move are retaken." '
        'with title "Live UI capture" buttons {"Cancel", "Start"} default button "Start" '
        'cancel button "Cancel" giving up after 10'
    )
    if subprocess.run(["osascript", "-e", script], capture_output=True).returncode != 0:
        sys.exit("cancelled")


def running_copy():
    for line in sh("pgrep", "-lf", "LiteNotch.app/Contents/MacOS/LiteNotch").splitlines():
        path = line.split(" ", 1)[1]
        return path.split("/Contents/MacOS/")[0]
    return None


def screen_width():
    b = sh("osascript", "-e", 'tell application "Finder" to get bounds of window of desktop')
    return int(b.split(", ")[2])


def shot(app, out, style, material, theme, tab, x, settle):
    data = tempfile.mkdtemp(prefix="lncap.", dir="/tmp")  # short: socket path limit
    settings = {
        "appearance": {"theme": theme, "accent": "#FF9E0A", "notch_style": style,
                       "closed_notch": "dark", "material": material, "shrink": "off"},
        "body": {"water_mins": 90, "stretch_mins": 60, "show": "both", "wander": False},
        "day": {"home_card": "body"},
    }
    Path(data, "state.json").write_text(json.dumps({"settings": settings}))
    toast = tab == "toast"
    env = dict(os.environ, LITENOTCH_DATA_DIR=data, LITENOTCH_BENCH_COMMANDS='[{"cmd":"body_drink"}]')
    if not toast:
        # `agents.usage`: a tab's sub-page (LITENOTCH_BENCH_PANE).
        name, _, pane = tab.partition(".")
        env.update(LITENOTCH_BENCH_OPEN="1", LITENOTCH_BENCH_TAB=name)
        if pane:
            env.update(LITENOTCH_BENCH_PANE=pane)
    try:
        for attempt in range(1, 4):
            wait_still()
            started = time.time()
            proc = subprocess.Popen([f"{app}/Contents/MacOS/LiteNotch"], env=env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(settle)
            if toast:
                # A banner over the socket, as a script would send one; the
                # panel stays closed, so the toast shows.
                subprocess.run([f"{app}/Contents/Helpers/litenotch", "notify", "Build finished",
                                "All tests passed", "--priority", "high"],
                               env=dict(os.environ, LITENOTCH_SOCKET=f"{data}/litenotch.sock"))
                time.sleep(1.5)
            subprocess.run(["screencapture", "-x", "-R", f"{x},0,{SHOT_W},{SHOT_H}", str(out)])
            touched = idle_secs() < time.time() - started
            proc.terminate()
            proc.wait()
            if not touched:
                return True
            print(f"  touched during the shot, retaking ({attempt}/3)", flush=True)
        return False
    finally:
        shutil.rmtree(data, ignore_errors=True)


def sheet(cells, path):
    from PIL import Image, ImageDraw, ImageFont
    font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    w, h, cols = SHOT_W, SHOT_H, 2
    rows = (len(cells) + cols - 1) // cols
    img = Image.new("RGB", (cols * w, rows * (h + 34)), "white")
    d = ImageDraw.Draw(img)
    for i, (file, label) in enumerate(cells):
        x, y = (i % cols) * w, (i // cols) * (h + 34)
        d.text((x + 8, y + 6), label, fill="black", font=font)
        img.paste(Image.open(file).resize((w, h)), (x, y + 34))
    img.save(path)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--app", default=str(ROOT / "dist/LiteNotch-bench.app"))
    p.add_argument("--build", action="store_true", help="run scripts/build-app.sh --bench first")
    p.add_argument("--styles", nargs="+", default=["attached", "island"])
    p.add_argument("--materials", nargs="+", default=["glass", "solid"])
    p.add_argument("--themes", nargs="+", default=["dark", "light"])
    p.add_argument("--tabs", nargs="+", default=["home"],
                   help="home music timer clipboard agents inbox settings calendar, "
                   "a sub-page as agents.usage, or toast (a banner with the panel closed)")
    p.add_argument("--label", default="live")
    p.add_argument("--out", required=True)
    p.add_argument("--settle", type=float, default=4.0, help="seconds from launch to shot")
    p.add_argument("--no-warn", action="store_true", help="skip the dialog (the wait for stillness stays)")
    a = p.parse_args()

    if a.build:
        subprocess.run([str(ROOT / "scripts/build-app.sh"), "--bench"], check=True)
    if not Path(a.app, "Contents/MacOS/LiteNotch").exists():
        sys.exit(f"no app at {a.app}; run with --build")
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    looks = list(itertools.product(a.styles, a.materials, a.themes, a.tabs))
    if not a.no_warn:
        warn(len(looks))

    previous = running_copy()
    if previous:
        sh("osascript", "-e", f'quit app id "{BUNDLE_ID}"')
        time.sleep(2)
    x = screen_width() // 2 - SHOT_W // 2
    failed = []
    try:
        for style, material, theme, tab in looks:
            name = f"{a.label}-{style}-{material}-{theme}-{tab}.png"
            print(name, flush=True)
            if not shot(a.app, out / name, style, material, theme, tab, x, a.settle):
                failed.append(name)
    finally:
        if previous:
            subprocess.run(["open", previous])
        sh("osascript", "-e", 'display notification "You can use the Mac again." '
           'with title "Live UI capture: Done"')

    for tab in a.tabs:
        cells = [(out / f"{a.label}-{s}-{m}-{t}-{tab}.png", f"{s} · {m} · {t} · {tab}")
                 for m in a.materials for t in a.themes for s in a.styles]
        path = out / f"sheet-{a.label}-{tab}.png"
        sheet(cells, path)
        print(f"sheet: {path}")
    if failed:
        print("still touched after 3 tries (look at these before trusting them):", *failed, sep="\n  ")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Before/after sample sheets of the closed notch, drawn by the app's own views.

For each git ref it checks the tree out into a temporary worktree and runs
`LiteNotchSnapshot --samples` (SampleRenderer.swift: the chosen fixtures in
the four layouts, with and without the waiting dot), then puts the images
side by side, one PNG per layout. Refs older than SampleRenderer get the
same drawing pasted into their SnapshotRenderer (LEGACY_*, can go once no
one compares against them). Nothing in the repository is changed. See .claude/skills/sample-sheet/SKILL.md.

    scripts/sample-sheet.py                          # peeks, main vs working tree
    scripts/sample-sheet.py --only pair media --dot off
    scripts/sample-sheet.py --refs main               # one column, no comparison
    scripts/sample-sheet.py --refs v0.2.7-beta main WORKTREE --layouts attached-notch
"""
import argparse
import fnmatch
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = subprocess.run(
    ["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True
).stdout.strip()
RENDERER = "macos/Sources/LiteNotchUI/SnapshotRenderer.swift"
LEGACY_ANCHOR = 'try add("\\(name)-closed", vm, expanded: false)'
# name -> (file prefix, has a camera notch, title)
LAYOUTS = {
    "attached-notch": ("", True, "Attached, with notch"),
    "island-notch": ("island-", True, "Island, with notch"),
    "notchless": ("notchless-", False, "Attached, no notch"),
    "island-notchless": ("island-notchless-", False, "Island, no notch"),
}
# The camera housing in the snapshots: 185 x 32 pt, drawn at 2x.
NOTCH_PX = (370, 64)


def sh(cmd, **kw):
    return subprocess.run(cmd, check=True, text=True, **kw)


def legacy_block(names):
    lst = ", ".join(f'"{n}"' for n in names)
    return f"""
            if [{lst}].contains(name) {{  // sample-sheet.py, temporary
                var island = vm
                island.settings.appearance.notchStyle = .island
                for (style, v) in [("", vm), ("island-", island)] {{
                    var plain = v
                    plain.waiting = false
                    var dotted = v
                    dotted.waiting = true
                    for (dot, w) in [("", plain), ("-dot", dotted)] {{
                        try add("sample-\\(style)\\(name)\\(dot)", w, expanded: false)
                        try add("sample-\\(style)notchless-\\(name)\\(dot)", w, expanded: false, notchless: true)
                    }}
                }}
            }}
"""


def commit_of(ref):
    """WORKTREE = the working tree with uncommitted changes to tracked files."""
    if ref == "WORKTREE":
        stash = sh(["git", "-C", ROOT, "stash", "create"], capture_output=True).stdout.strip()
        return stash or "HEAD"
    return ref


def render(ref, patterns, out, tmp):
    wt = os.path.join(tmp, "wt-" + ref.replace("/", "_"))
    sh(["git", "-C", ROOT, "worktree", "add", "--detach", "-q", wt, commit_of(ref)])
    try:
        fixtures = os.path.join(wt, "macos/Fixtures")
        names = sorted(
            f[:-5] for f in os.listdir(fixtures)
            if f.endswith(".json") and f != "schema.json"
            and any(fnmatch.fnmatch(f[:-5], p) for p in patterns)
        )
        if not names:
            sys.exit(f"{ref}: no fixture matches {patterns}")
        args = [fixtures, out]
        if os.path.exists(os.path.join(wt, "macos/Sources/LiteNotchUI/SampleRenderer.swift")):
            args = ["--samples", ",".join(names)] + args
        else:
            path = os.path.join(wt, RENDERER)
            src = open(path).read()
            i = src.find(LEGACY_ANCHOR)
            if i < 0:
                sys.exit(f"{ref}: anchor not found in {RENDERER}; update LEGACY_ANCHOR in this script")
            j = src.index("\n", i) + 1
            open(path, "w").write(src[:j] + legacy_block(names) + src[j:])
        print(f"rendering {ref} ({len(names)} fixtures)…", file=sys.stderr)
        sh(["swift", "run", "-c", "debug", "--package-path", os.path.join(wt, "macos"),
            "LiteNotchSnapshot", *args], stdout=subprocess.DEVNULL)
        return names
    finally:
        sh(["git", "-C", ROOT, "worktree", "remove", "--force", wt])


def dashed_outline(img):
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    w, h = NOTCH_PX
    x0 = (img.width - w) // 2
    pts = [(x0, 0), (x0, h), (x0 + w, h), (x0 + w, 0)]
    for a, b in zip(pts, pts[1:]):
        length = max(abs(b[0] - a[0]), abs(b[1] - a[1]))
        for k in range(0, length, 12):
            s, e = k / length, min(k + 6, length) / length
            d.line([(a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s),
                    (a[0] + (b[0] - a[0]) * e, a[1] + (b[1] - a[1]) * e)],
                   fill=(255, 80, 80, 255), width=2)


def compose(dirs, refs, names, layouts, dots, crop, outdir):
    from PIL import Image, ImageDraw, ImageFont
    try:
        font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 26)
    except OSError:
        font = ImageFont.load_default()
    written = []
    for lay in layouts:
        pre, notch, title = LAYOUTS[lay]
        rows = [(n, d) for n in names for d in dots]
        imgs = {}
        for r, d in zip(refs, dirs):
            for n, dot in rows:
                f = os.path.join(d, f"sample-{pre}{n}{dot}.png")
                if os.path.exists(f):
                    imgs[r, n, dot] = Image.open(f).convert("RGBA")
        if not imgs:
            continue
        W = next(iter(imgs.values())).width
        H = min(next(iter(imgs.values())).height, crop)
        lab, gap, top = 300, 12, 100
        sheet = Image.new("RGB", (lab + len(refs) * (W + gap), top + len(rows) * (H + gap)), "white")
        dr = ImageDraw.Draw(sheet)
        dr.text((10, 15), title, fill="black", font=font)
        if notch:
            dr.text((10, 55), "red dashes: camera notch", fill=(200, 40, 40), font=font)
        for k, r in enumerate(refs):
            dr.text((lab + k * (W + gap), 55), "working tree" if r == "WORKTREE" else r, fill="black", font=font)
        for i, (n, dot) in enumerate(rows):
            y = top + i * (H + gap)
            dr.text((10, y + H // 2 - 14), n + (" + dot" if dot else ""), fill="black", font=font)
            for k, r in enumerate(refs):
                im = imgs.get((r, n, dot))
                if im is None:
                    dr.text((lab + k * (W + gap), y + H // 2 - 14), "(no fixture)", fill="gray", font=font)
                    continue
                im = im.crop((0, 0, W, H))
                if notch:
                    dashed_outline(im)
                sheet.paste(im, (lab + k * (W + gap), y), im)
        out = os.path.join(outdir, f"sheet-{lay}.png")
        sheet.save(out)
        written.append(out)
    return written


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--refs", nargs="+", default=["origin/main", "WORKTREE"],
                    help="git refs, one column each (WORKTREE = uncommitted working tree). Default: origin/main WORKTREE")
    ap.add_argument("--only", nargs="+", default=["peek-*"],
                    help="fixture names or globs from macos/Fixtures. Default: peek-*")
    ap.add_argument("--layouts", nargs="+", default=list(LAYOUTS), choices=list(LAYOUTS))
    ap.add_argument("--dot", choices=["both", "on", "off"], default="both", help="the waiting dot")
    ap.add_argument("--crop", type=int, default=120, help="pixel height kept of each image (2x)")
    ap.add_argument("--out", default=None, help="output folder (default: a new temp folder)")
    a = ap.parse_args()
    try:
        import PIL  # noqa: F401
    except ImportError:
        sys.exit("needs Pillow: python3 -m pip install --user pillow")

    outdir = os.path.abspath(a.out or tempfile.mkdtemp(prefix="litenotch-sheet-"))
    os.makedirs(outdir, exist_ok=True)
    dots = {"both": ["", "-dot"], "on": ["-dot"], "off": [""]}[a.dot]
    tmp = tempfile.mkdtemp(prefix="ln-sheet-")
    try:
        dirs, names = [], set()
        for k, r in enumerate(a.refs):
            d = os.path.join(outdir, f"{k}-" + r.replace("/", "_"))
            names |= set(render(r, a.only, d, tmp))
            dirs.append(d)
        for p in compose(dirs, a.refs, sorted(names), a.layouts, dots, a.crop, outdir):
            print(p)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()

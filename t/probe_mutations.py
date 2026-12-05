#!/usr/bin/env python3
"""Mutation check: break the addon in a scratch copy and confirm the harness fails."""
import os, shutil, subprocess, tempfile
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
mutants = {
    "no page raise": ("local BIG_PAGE = 100000", "local BIG_PAGE = 88"),
    "no relayout": ("hooksecurefunc(BankPanel, \"GenerateItemSlotsForSelectedTab\", relayout)", "-- unhooked"),
    "no widen": ("local width = origWidth + (cols - BASE_COLS) * pitchX", "local width = origWidth"),
    "no restore": ("\t\tsetWidth(panel, origWidth)\n\t\tlast.slots", "\t\tlast.slots"),
}
for name, (a, b) in mutants.items():
    d = tempfile.mkdtemp(dir=os.environ.get("TMPDIR"))
    try:
        shutil.copytree(os.path.join(root, "OnePageBank"), os.path.join(d, "OnePageBank"))
        shutil.copytree(os.path.join(root, "t"), os.path.join(d, "t"))
        p = os.path.join(d, "OnePageBank", "OnePageBank.lua")
        s = open(p).read()
        assert a in s, name
        open(p, "w").write(s.replace(a, b, 1))
        r = subprocess.run(["luajit", "t/harness.lua"], cwd=d, capture_output=True, text=True)
        print(f"{name}: {'caught' if r.returncode else 'NOT CAUGHT'}")
    finally:
        shutil.rmtree(d)

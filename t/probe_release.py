#!/usr/bin/env python3
"""Check the release: wowupd installs it anonymously into a throwaway folder, and this PC's
installed copy matches the release zip file-for-file."""
import hashlib, json, os, shutil, subprocess, tempfile, zipfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
zp = root / "dist" / "OnePageBank-v0.1.0-forever.zip"
prefix = json.load(open(Path.home() / ".config/faugus-launcher/config.json"))["default-prefix"]
game = next(Path(prefix).rglob("_forever_/Interface/AddOns"))

def sha(b): return hashlib.sha256(b).hexdigest()

with zipfile.ZipFile(zp) as z:
    want = {n: sha(z.read(n)) for n in z.namelist() if not n.endswith("/")}
have = {f"OnePageBank/{p.name}": sha(p.read_bytes()) for p in (game / "OnePageBank").iterdir()}
print("installed copy matches release:", want == have)

wowupd = shutil.which("wowupd")
print("wowupd:", wowupd)
tmp = Path(tempfile.mkdtemp(dir=os.environ.get("TMPDIR")))
try:
    addons = tmp / "AddOns"; addons.mkdir()
    env = {k: v for k, v in os.environ.items() if "TOKEN" not in k and "GH_" not in k}
    env.update(HOME=str(tmp / "home"), WOWUPD_STATE=str(tmp / "state"))
    (tmp / "home").mkdir()
    r = subprocess.run([wowupd, "--path", str(addons), "--force", "add", "https://github.com/shrimptec/OnePageBank"],
                       env=env, capture_output=True, text=True, timeout=120)
    print("wowupd exit:", r.returncode)
    print((r.stdout + r.stderr).strip()[-600:])
    toc = addons / "OnePageBank" / "OnePageBank.toc"
    print("anonymous install has toc:", toc.exists(), "| version line:",
          next((l for l in toc.read_text().splitlines() if l.startswith("## Version")), None) if toc.exists() else None)
finally:
    shutil.rmtree(tmp)

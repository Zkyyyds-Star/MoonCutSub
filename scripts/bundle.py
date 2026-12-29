"""Assemble only the demo assets, then exercise the CLI from the extracted ZIP."""
import argparse
import hashlib
import re
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "_build"
VERSION = re.search(r'^version\s*=\s*"([^"]+)"', (ROOT / "moon.mod").read_text("utf-8"), re.M)[1]


def bundle():
    html = BUILD / "MoonCutSub.html"
    if f"v{VERSION}</span>" not in html.read_text("utf-8"):
        raise ValueError("Rebuild the offline page with the current version")
    files = {
        "MoonCutSub.html": html,
        "main.js": BUILD / "js/release/build/cmd/main/main.js",
        "README.md": ROOT / "RELEASE.md",
        "LICENSE": ROOT / "LICENSE",
        "THIRD_PARTY_NOTICES.txt": BUILD / "THIRD_PARTY_NOTICES.txt",
        "scripts/verify.mjs": ROOT / "scripts/verify.mjs",
        "examples/README.md": ROOT / "examples/README.md",
    }
    for name in ["studio", "replay", "replay-lag", "shift", "wrong-line", "clipped", "clean"]:
        for file in ["source.srt", "keep.csv", "edited.srt"] + (
            ["control.srt"] if name in ("studio", "wrong-line") else []
        ):
            path = f"examples/{name}/{file}"
            files[path] = ROOT / path
    archive = BUILD / "MoonCutSub-offline.zip"
    with ZipFile(archive, "w") as out:
        for name, path in files.items():
            info = ZipInfo(name)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            out.writestr(info, path.read_bytes(), compress_type=ZIP_DEFLATED)
    with tempfile.TemporaryDirectory(prefix="MoonCutSub offline ") as temp:
        with ZipFile(archive) as package:
            package.extractall(temp)
        subprocess.run(["node", "scripts/verify.mjs", "main.js"], cwd=temp, check=True)
    checksums = "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in (html, archive))
    (BUILD / "SHA256SUMS.txt").write_bytes(checksums.encode("ascii"))
    print(checksums, end="")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="require a matching version tag when releasing")
    tag = parser.parse_args().tag
    if tag is not None and tag != "v" + VERSION:
        parser.error("Tag must match the module version")
    bundle()

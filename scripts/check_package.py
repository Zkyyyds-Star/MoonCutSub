"""Exercise the public API in a fresh module, using a ZIP or the registry."""
import argparse
import json
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = (ROOT / "moon.mod").read_text(encoding="utf-8")
MODULE = re.search(r'^name\s*=\s*"([^"]+)"', MANIFEST, re.M)[1]
VERSION = re.search(r'^version\s*=\s*"([^"]+)"', MANIFEST, re.M)[1]


def moon(cwd, *args):
    subprocess.run(["moon", *args], cwd=cwd, check=True)


def write_tests(consumer):
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    snippet = readme.split("```moonbit\n")[1].split("\n```")[0]
    cases = [snippet]
    for name, field, count in [
        ("replay", "missing", 1),
        ("shift", "shifted", 1),
        ("clipped", "review", 1),
        ("wrong-line", "review", 1),
        ("clean", "matched", 3),
        ("replay-lag", "shifted", 4),
        ("studio", "shifted", 3),
    ]:
        def fixture(filename):
            data = (ROOT / "examples" / name / filename).read_text(encoding="utf-8")
            return json.dumps(data, ensure_ascii=False)

        cases.append(f'''test "{name}" {{
  let source = @mooncutsub.parse_srt({fixture("source.srt")})
  let clips = @mooncutsub.parse_cuts({fixture("keep.csv")})
  let edited = @mooncutsub.parse_srt({fixture("edited.srt")})
  let report = @mooncutsub.audit(source, clips, edited)
  assert_eq(report.summary.{field}, {count})
}}''')
    (consumer / "use_test.mbt").write_text("\n\n".join(cases) + "\n", encoding="utf-8")


def verify(base, registry):
    consumer = base / "consumer"
    consumer.mkdir()
    name = 'name = "smoke/use"\n'
    manifest = consumer / "moon.mod"
    manifest.write_text(name, encoding="utf-8")
    if registry:
        moon(consumer, "add", f"{MODULE}@{VERSION}")
    else:
        moon(ROOT, "package")
        archive = ROOT / "_build" / "publish" / f"{MODULE.replace('/', '-')}-{VERSION}.zip"
        with zipfile.ZipFile(archive) as package:
            package.extractall(base / "lib")
        manifest.write_text(name + f'import {{ "{MODULE}@{VERSION}", }}\n', encoding="utf-8")
        moon(base, "work", "init", "./lib", "./consumer")
    (consumer / "moon.pkg").write_text(f'import {{ "{MODULE}", }} for "test"\n', encoding="utf-8")
    write_tests(consumer)
    moon(consumer, "test", ".", "--deny-warn")
    moon(consumer, "test", ".", "--target", "js", "--deny-warn")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", action="store_true", help="use moon add instead of a local ZIP")
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="mooncutsub-") as temp:
        verify(Path(temp), options.registry)

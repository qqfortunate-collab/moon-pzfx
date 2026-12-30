"""Verify the local release ZIP and consume its public API without publishing."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
from zipfile import BadZipFile, ZipFile

CONSUMER = '''fn main {
  let text =
    #|<GraphPadPrismFile xmlns="http://graphpad.com/prism/Prism.htm">
    #|<Table ID="T" TableType="XY" XFormat="numbers" YFormat="SEN">
    #|<XColumn><Subcolumn><d>4</d></Subcolumn></XColumn>
    #|<YColumn><Subcolumn><d>10</d></Subcolumn><Subcolumn><d Excluded="1">0,75</d></Subcolumn><Subcolumn><d>8</d></Subcolumn></YColumn>
    #|</Table></GraphPadPrismFile>
  match @pzfx.parse(text, file="outside.pzfx") {
    Err(d) => println(d.describe())
    Ok(r) => {
      println(r.exit_code())
      println(r.json_text())
      println(r.tables_csv())
      println(r.cells_csv())
    }
  }
}
'''


def require(condition, message):
    if not condition:
        raise ValueError(message)


def moon(cwd, *args):
    cmd = subprocess.run(["moon", *args], cwd=cwd, capture_output=True, timeout=120)
    if cmd.returncode:
        raise ValueError(f"moon {args[0]} failed: {cmd.stderr.decode('utf-8', 'replace')[-1200:]}")
    return cmd.stdout.decode("utf-8").replace("\r\n", "\n")


def unpack(root, archive, dest):
    sources = json.loads((root / "fixtures/sources.json").read_text(encoding="utf-8"))
    hashes = {"fixtures/tables/" + f["file"]: f["tables_sha256"] for f in sources}
    require(len(hashes) == len(sources) == 6, "expected six distinct fixtures")
    originals = {f["zenodo_md5"] for f in sources}
    required = {
        "moon.mod", "moon.pkg", "README.md", "LICENSE", "cmd/main/moon.pkg", "docs/format.md",
        "fixtures/NOTICE.md", "fixtures/sources.json", "fixtures/synthetic/edge.pzfx",
        "fixtures/expected/cells.csv", "fixtures/expected/tables.csv", *hashes,
        "web/moon.pkg", "web/engine.mbt", "web/build.mjs", "web/template.html",
        "web/cooling.pzfx", "web/grouped.pzfx", "web/app.js", "web/worker.js", "web/style.css",
    }
    for pattern in ("*.mbt", "cmd/main/*.mbt"):
        required.update(p.relative_to(root).as_posix() for p in root.glob(pattern))
    optional = {"pkg.generated.mbti", "cmd/main/pkg.generated.mbti", "web/pkg.generated.mbti",
                "fixtures/README.md", "fixtures/synthetic/README.md"}
    optional.update({"tests/acceptance.py", "tests/check_package.py", "tests/check_external.py",
                     "tests/check_grouped.py", "tests/check_offline.mjs"})
    with ZipFile(archive) as z:
        names = set(z.namelist())
        require(len(names) == len(z.infolist()), "duplicate ZIP member")
        require(required <= names, f"missing required members: {sorted(required - names)}")
        require(names <= required | optional, "unexpected member, inspect moon package --list")
        for item in z.infolist():
            name = item.filename
            require(re.fullmatch(r"(?:[\w-]+/)*[\w-]+(?:\.[\w-]+)*", name)
                    and not stat.S_ISLNK(item.external_attr >> 16), "invalid ZIP path or link")
            source = root / name
            require(source.resolve().is_relative_to(root) and item.file_size == source.stat().st_size,
                    f"unexpected size or symlink: {name}")
            data = z.read(item)
            require(data == source.read_bytes(), f"stale archive member: {name}")
            require(hashlib.md5(data, usedforsecurity=False).hexdigest() not in originals,
                    "original PZFX file found")
            if name in hashes:
                require(hashlib.sha256(data).hexdigest() == hashes[name], f"fixture mismatch: {name}")
        z.extractall(dest)
    print(f"Package OK: {len(names)} files, six verified fixtures.")


def consume(work, root, name, version):
    dep = Path(".mooncakes/Milky2018/xml")
    require((root / dep / "moon.mod").is_file(), "first resolve XML via moon check")
    shutil.copytree(root / dep, work / dep)
    consumer = work / "consumer"
    consumer.mkdir()
    (work / "moon.work").write_text('members = ["./consumer", "./package"]\n', encoding="utf-8")
    (consumer / "moon.mod").write_text(
        f'name = "qa/consumer"\nversion = "0.1.0"\nimport {{ "{name}@{version}", }}\n', encoding="utf-8")
    (consumer / "moon.pkg").write_text(
        f'import {{ "{name}" @pzfx, }}\npkgtype(kind: "executable")\n', encoding="utf-8")
    (consumer / "main.mbt").write_text(CONSUMER, encoding="utf-8")
    result = moon(work, "run", "--target", "js", "--frozen", "--deny-warn", "consumer")
    head, tables, cells = result.strip().split("\n\n")
    status, payload = head.split("\n", 1)
    report = json.loads(payload)
    table, = csv.DictReader(io.StringIO(tables))
    rows = list(csv.DictReader(io.StringIO(cells)))
    require(status == "0" and not report["diagnostics"], "public parse failed")
    require(table["roles"] == report["tables"][0]["roles"] == "mean|sem|n", "wrong summary roles")
    for data in (rows, report["cells"]):
        require([(v["role"], v["raw"]) for v in data] == [
            ("mean", "10"), ("sem", "0,75"), ("n", "8")], "unexpected exported cells")
    require(rows[1]["excluded"] == "true" and report["cells"][1]["excluded"] is True, "lost exclusion")
    print(f"External consumer OK: {name}@{version} parse, CSV and JSON.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--archive", type=Path, help="verify an already built module ZIP")
    args = parser.parse_args()
    root = args.root.resolve()
    manifest = (root / "moon.mod").read_text(encoding="utf-8")
    fields = dict(re.findall(r'^(name|version)\s*=\s*"([\w./+-]+)"', manifest, re.M))
    name, version = fields["name"], fields["version"]
    if not args.archive:
        moon(root, "package", "--frozen")
    archive = args.archive or root / "_build/publish" / f"{name.replace('/', '-')}-{version}.zip"
    with tempfile.TemporaryDirectory(prefix="moon-pzfx-consumer-") as tmp:
        unpack(root, archive, Path(tmp) / "package")
        consume(Path(tmp), root, name, version)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, IndexError, subprocess.TimeoutExpired, BadZipFile) as exc:
        raise SystemExit(str(exc) if isinstance(exc, ValueError) else type(exc).__name__) from None

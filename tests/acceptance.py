"""Check the published PZFX fixtures and the release JS CLI using Python 3.10+."""

import argparse
import csv
import hashlib
import json
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIX = ROOT / "fixtures"
CLI = ROOT / "_build/js/release/build/cmd/main/main.js"
COUNTS = {
    "table_no", "sequence_no", "rows", "series", "width", "output_rows",
    "empty_y", "excluded_y", "row", "series_no", "sub_no",
}
EDGE_CODES = [
    "UNSUPPORTED_Y_FORMAT", "COLUMN_MISMATCH", "X_CONFLICT", "INVALID_EXCLUDED",
]


def check(actual, expected, where):
    if type(actual) is not type(expected) or actual != expected:
        raise AssertionError(f"{where}: expected {expected!r}, got {actual!r}")


def read_csv(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream, strict=True)
        rows = list(reader)
    check(stream.newlines, "\r\n", f"{path} line endings")
    return reader.fieldnames, rows


def typed(row):
    """Interpret only schema fields. In particular, X and Y text stays verbatim."""
    values = dict(row)
    for key in COUNTS.intersection(row):
        values[key] = int(row[key]) if row[key] else None
    for key in ("excluded", "x_excluded"):
        if key in row:
            values[key] = {"true": True, "false": False}[row[key]]
    return values


def fixtures():
    manifest = json.loads((FIX / "sources.json").read_text(encoding="utf-8"))
    files = {item["file"]: item["tables_sha256"] for item in manifest}
    check(len(files), 6, "public files")
    for name, digest in files.items():
        check(hashlib.sha256((FIX / "tables" / name).read_bytes()).hexdigest(), digest, name)
    golden = {k: read_csv(FIX / "expected" / f"{k}.csv") for k in ("tables", "cells")}
    tables, cells = golden["tables"][1], golden["cells"][1]
    check({t["file"] for t in tables}, set(files), "table sources")
    check(Counter(t["status"] for t in tables), Counter(ok=15, unsupported=2), "tables")
    check(Counter(c["state"] for c in cells), Counter(value=710, empty=7), "Y slots")
    check(sum("," in c["raw"] for c in cells), 269, "decimal commas")
    # Require the exact golden coordinate sequence, including empty positions.
    coords = [(t["file"], t["table_no"], t["table_id"], r, s, j, role)
              for t in tables if t["status"] == "ok"
              for r in range(1, int(t["rows"]) + 1)
              for s in range(1, int(t["series"]) + 1)
              for j, role in enumerate(t["roles"].split("|"), 1)]
    check(len(coords), 717, "expected positions")
    for i, (cell, coord) in enumerate(zip(cells, coords, strict=True), 1):
        check((cell["file"], cell["table_no"], cell["table_id"], int(cell["row"]),
               int(cell["series_no"]), int(cell["sub_no"]), cell["role"]), coord, f"cell {i}")
    edge = ET.parse(FIX / "synthetic/edge.pzfx").findall("{*}Table")
    check([t.get("YFormat") for t in edge],
          ["SD", "SE", "SEN", "SEM", "SDN", "replicates", "replicates"], "edge inputs")
    print("Fixture checks passed: 6 files, 17 tables, 717 Y slots, 7 edge cases.")
    return files, golden


def invoke(cli, src, out, status, *codes, fmt=None, xy_only=False):
    cmd = ["node", cli, src, "--out", out]
    if xy_only:
        cmd.append("--xy-only")
    if fmt:
        cmd += ["--format", fmt]
    run = subprocess.run(cmd, capture_output=True, encoding="utf-8", timeout=30)
    check(run.returncode, status, f"{src.name} {fmt or 'default'} {run.stderr}")
    for code in codes:
        check(code in run.stderr, True, f"{src.name} expected {code} in {run.stderr!r}")


def export(cli, src, out, golden, fmt=None, edge=False, xy_only=False):
    expected = {k: [r for r in rows if r["file"] == src.name]
                for k, (_, rows) in golden.items()}
    errors = (list(enumerate(EDGE_CODES, 4)) if edge else
              [(int(t["table_no"]), t["code"]) for t in expected["tables"] if t["code"]])
    invoke(cli, src, out, 2 if errors else 0, *(c for _, c in errors), fmt=fmt, xy_only=xy_only)
    outputs = {"report.json"} if fmt != "csv" else set()
    if fmt != "json":
        outputs.update(["tables.csv", "cells.csv"])
    check({p.name for p in out.iterdir()}, outputs, f"{src.name} output files")
    report = json.loads((out / "report.json").read_text(encoding="utf-8")) if fmt != "csv" else {}
    for key, (header, _) in golden.items():
        if fmt != "json":
            cols, rows = read_csv(out / f"{key}.csv")
            check(cols, header, f"{src.name} {key} header")
            if not edge:
                check(len(rows), len(expected[key]), f"{src.name} {key} length")
                for i, row in enumerate(rows):
                    check(row, expected[key][i], f"{src.name} {key}[{i}]")
        else:
            rows = expected[key]
        if fmt != "csv":
            check(len(report[key]), len(rows), f"{src.name} JSON {key} length")
            for i, (obj, row) in enumerate(zip(report[key], rows)):
                check(set(obj), set(header), f"{src.name} {key}[{i}] fields")
                for field, value in typed(row).items():
                    check(obj[field], value, f"{src.name} JSON {key}[{i}].{field}")
    if fmt != "csv":
        diagnostics = report["diagnostics"]
        check(sorted((d["table_no"], d["code"]) for d in diagnostics), errors, "diagnostics")
        for d in diagnostics:
            check(d["file"], src.name, "diagnostic file")
            check(d["table_id"], report["tables"][d["table_no"] - 1]["table_id"], "diagnostic ID")
            check(bool(d["message"].strip()), True, "diagnostic message")
    return report


def check_edge(report):
    tables, cells = report["tables"], report["cells"]
    check([t["table_id"] for t in tables], [f"Table{i}" for i in range(1, 8)], "table order")
    check([t["sequence_no"] for t in tables], [2, 1, 3, 4, 5, 6, 7], "reference order")
    check([t["table_title"] for t in tables[:2]], ["Shared", "Shared"], "duplicate titles")
    check([t["status"] for t in tables], ["ok"] * 3 + ["unsupported"] + ["invalid"] * 3, "status")
    check([t["code"] for t in tables], [""] * 3 + EDGE_CODES, "table error codes")
    check([t["output_rows"] for t in tables], [4, 4, 3, 0, 0, 0, 0], "output counts")
    check([c["table_no"] for c in cells], [1] * 4 + [2] * 4 + [3] * 3, "emitted tables")
    check([c["role"] for c in cells], ["mean", "sd"] * 2 + ["mean", "sem"] * 3 + ["n"], "roles")
    check([c["raw"] for c in cells], ["5.00", "0.1", "7", "", "0", "", "8", "0,2", "8", "0.4", "6"], "raw")
    check(cells[0]["series_title"], 'A, "B"', "rich title")
    check([(i, c["state"]) for i, c in enumerate(cells) if c["state"] != "value"],
          [(3, "missing"), (5, "empty")], "empty vs missing")
    check([i for i, c in enumerate(cells) if c["excluded"]], [2, 7], "excluded Y")
    check([i for i, c in enumerate(cells) if c["x_excluded"]], [4, 5], "excluded X")


def with_one_way(src, golden):
    """Add the raw columns from the XML to a copy of the original XY-only baseline."""
    expected = {k: (fields, [dict(r) for r in rows if r["file"] == src.name])
                for k, (fields, rows) in golden.items()}
    tables, cells = expected["tables"][1], expected["cells"][1]
    original = ET.parse(src).findall(".//{*}Table")
    extra = []
    for number, tid in [(6, "Table53"), (7, "Table54")]:
        table = original[number - 1]
        check(table.get("ID"), tid, "OneWay ID")
        check(table.get("TableType"), "OneWay", "OneWay table")
        check(table.get("XFormat"), "none", "OneWay X")
        check(table.get("YFormat"), None, "OneWay raw Y")
        tables[number - 1].update(roles="value", status="ok", code="", output_rows="15",
                                  empty_y="0", excluded_y="0")
        cols = table.findall("{*}YColumn")
        check(len(cols), 5, "OneWay series")
        for j, col in enumerate(cols, 1):
            series = "".join(col.find("{*}Title").itertext())
            sub, = col.findall("{*}Subcolumn")
            values = sub.findall("{*}d")
            check(len(values), 3, "OneWay observations")
            for i, item in enumerate(values, 1):
                extra.append(dict(
                    file=src.name, table_no=str(number), table_id=tid, row=str(i), row_title="",
                    x_raw="", x_state="missing", x_excluded="false", series_no=str(j),
                    series_title=series, sub_no="1", sub_title="", role="value",
                    raw=item.text, state="value", excluded="false",
                ))
    check(len(extra), 30, "independently read OneWay positions")
    cells.extend(extra)
    cells.sort(key=lambda c: tuple(int(c[k]) for k in ("table_no", "row", "series_no", "sub_no")))
    return expected


def run_cli(cli, work, files, golden):
    for name in files:
        src = work / name
        shutil.copyfile(FIX / "tables" / name, src)
        if name == "viability.pzfx":
            export(cli, src, work / "xy-baseline", golden, xy_only=True)
            report = export(cli, src, work / src.stem, with_one_way(src, golden))
            check(len(report["cells"]), 246, "XY and OneWay in one document")
        else:
            export(cli, src, work / src.stem, golden)
        check(hashlib.sha256(src.read_bytes()).hexdigest(), files[name], f"{name} unchanged")
    src = work / "edge.pzfx"
    shutil.copyfile(FIX / "synthetic" / src.name, src)
    check_edge(export(cli, src, work / "edge", golden, "both", edge=True))
    src = ROOT / "web/grouped.pzfx"
    out = work / "grouped"
    invoke(cli, src, out, 0)
    groups = json.loads((out / "report.json").read_text(encoding="utf-8"))
    check([t["table_type"] for t in groups["tables"]], ["OneWay", "TwoWay"], "group layouts")
    check([t["output_rows"] for t in groups["tables"]], [8, 18], "group positions")
    check([t["empty_y"] for t in groups["tables"]], [1, 2], "group blanks")
    check(groups["cells"][8]["row_title"], "左侧", "TwoWay row label")
    check(groups["cells"][13]["excluded"], True, "TwoWay excluded")
    check(groups["cells"][16]["state"], "empty", "TwoWay blank")
    check(groups["cells"][25]["state"], "missing", "TwoWay missing")
    check(read_csv(out / "cells.csv")[1][13]["excluded"], "true", "group CSV excluded")
    invoke(cli, src, work / "skip-grouped", 2, "UNSUPPORTED_TABLE_TYPE", xy_only=True)
    for fmt in ("csv", "json"):
        export(cli, work / "c1.pzfx", work / fmt, golden, fmt)

    out = work / "collision"
    out.mkdir()
    (out / "cells.csv").write_bytes(b"existing")
    invoke(cli, work / "c1.pzfx", out, 1, "OUTPUT_IO")
    check((out / "cells.csv").read_bytes(), b"existing", "overwrite protection")
    invoke(cli, work / "absent.pzfx", work / "absent", 1, "INPUT_IO")
    empty = '<GraphPadPrismFile xmlns="http://graphpad.com/prism/Prism.htm"/>'
    for name, content, code in [("empty.pzfx", empty, "NO_TABLES"),
                                ("bad.pzfx", empty[:-2] + ">", "INVALID_XML"),
                                ("new.prism", "PK", "UNSUPPORTED_FILE")]:
        (work / name).write_text(content, encoding="utf-8")
        invoke(cli, work / name, work / code, 1, code)
    print("CLI checks passed: 717 XY + 30 OneWay positions, grouped sample, CSV, JSON, edge cases, format selection and file errors.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", type=Path, default=CLI, help="built JavaScript entry point")
    parser.add_argument("--fixtures-only", action="store_true", help="skip running Node.js")
    args = parser.parse_args()
    files, golden = fixtures()
    if not args.fixtures_only:
        if not args.cli.is_file():
            parser.error(f"build the JS CLI first or use --cli PATH ({args.cli} missing)")
        with tempfile.TemporaryDirectory(prefix="pzfx 核验 ", dir=ROOT) as tmp:
            run_cli(args.cli.resolve(), Path(tmp), files, golden)

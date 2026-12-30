"""Offline check against the original CRAN pzfx inst/extdata/exponential_decay.pzfx."""

import argparse
import csv
import hashlib
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET

SHA256 = "52a2c79efb6f3976f569dd70a52dd654b3ec4e7465c07edeb48c01da23255dbf"


def check(actual, expected, where):
    if type(actual) is not type(expected) or actual != expected:
        raise AssertionError(f"{where}: expected {expected!r}, got {actual!r}")


def title(element):
    node = element.find("Title")
    return "" if node is None else "".join(node.itertext())


def reading(node):
    text = "".join(node.itertext())
    return text, "value" if text.strip() else "empty", node.get("Excluded") in ("1", "true")


def reference(source):
    data = source.read_bytes()
    check(hashlib.sha256(data).hexdigest(), SHA256, "original input SHA-256")
    root = ET.fromstring(data)
    check(root.tag, "GraphPadPrismFile", "unqualified root")
    check(root.get("PrismXMLVersion"), "5.00", "version")
    table, = root.findall("Table")
    ref, = root.findall("TableSequence/Ref")
    check(ref.get("ID"), table.attrib["ID"], "table reference")
    check(table.attrib["YFormat"], "replicates", "Y format")
    x = table.find("XColumn")
    xs = x.findall("Subcolumn/d")
    ys = table.findall("YColumn")
    width = int(table.attrib["Replicates"])
    check((len(xs), len(ys), width), (13, 2, 3), "original shape")
    common = dict(file=source.name, table_no=1, table_id=table.attrib["ID"])
    cells = []
    for i, xnode in enumerate(xs, 1):
        x_raw, x_state, x_excluded = reading(xnode)
        for j, y in enumerate(ys, 1):
            subs = y.findall("Subcolumn")
            check(len(subs), width, "subcolumns")
            for k, sub in enumerate(subs, 1):
                ds = sub.findall("d")
                check(len(ds), len(xs), "subcolumn height")
                raw, state, excluded = reading(ds[i - 1])
                cells.append(dict(
                    **common, row=i, row_title="", x_raw=x_raw, x_state=x_state,
                    x_excluded=x_excluded, series_no=j, series_title=title(y),
                    sub_no=k, sub_title=title(sub), role="replicate",
                    raw=raw, state=state, excluded=excluded,
                ))
    blanks = sum(c["state"] == "empty" for c in cells)
    check((len(cells), blanks), (78, 4), "Y positions and explicit blanks")
    summary = dict(
        **common, sequence_no=1, table_title=title(table), table_type=table.attrib["TableType"],
        x_format=table.attrib["XFormat"], x_title=title(x), y_format=table.attrib["YFormat"],
        rows=len(xs), series=len(ys), width=width, roles="|".join(["replicate"] * width),
        status="ok", code="", output_rows=len(cells), empty_y=blanks,
        excluded_y=sum(c["excluded"] for c in cells),
    )
    return {"tables": [summary], "cells": cells, "diagnostics": []}


def verify(out, expected):
    report = json.loads((out / "report.json").read_text(encoding="utf-8"))
    check(set(report), set(expected), "JSON keys")
    check(report["diagnostics"], [], "diagnostics")
    for key in ("tables", "cells"):
        records = expected[key]
        with (out / f"{key}.csv").open(encoding="utf-8", newline="") as f:
            reader = csv.reader(f, strict=True)
            check(next(reader), list(records[0]), f"{key} CSV header")
            for i, (xml, row, obj) in enumerate(zip(records, reader, report[key], strict=True), 1):
                text = [str(v).lower() if isinstance(v, bool) else str(v) for v in xml.values()]
                check(row, text, f"{key} CSV row {i}")
                check(set(obj), set(xml), f"{key} JSON keys {i}")
                for field, val in xml.items():
                    check(obj[field], val, f"{key} JSON row {i} field {field}")


def run_comparison(description, read_reference, checksum):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("source", type=Path, help="Local copy of the unmodified external PZFX")
    default_cli = Path(__file__).resolve().parents[1] / "_build/js/release/build/cmd/main/main.js"
    parser.add_argument("--cli", type=Path, default=default_cli, help="Compiled main.js")
    args = parser.parse_args()
    expected = read_reference(args.source)
    with TemporaryDirectory(prefix="pzfx-external-") as tmp:
        out = Path(tmp) / "export"
        subprocess.run(["node", args.cli, args.source, "--out", out], check=True, timeout=30)
        verify(out, expected)
    check(hashlib.sha256(args.source.read_bytes()).hexdigest(), checksum, "unchanged source")


if __name__ == "__main__":
    run_comparison(__doc__, reference, SHA256)
    print("PASS: CRAN pzfx, 1 XY table, 78 Y positions, 4 blanks. CSV and JSON match XML.")

"""Offline verification of the unchanged Zenodo 5636841 PZFX (CC0)."""

from collections import Counter
import hashlib
import xml.etree.ElementTree as ET

from check_external import check, run_comparison, title

SHA256 = "a2a507652bcecbaea4b70ed4cfc5a47c31704d16384ed8973a4878bab53e40ba"


def text(node):
    return "" if node is None else "".join(node.itertext())


def reference(source):
    data = source.read_bytes()
    check(hashlib.sha256(data).hexdigest(), SHA256, "original input SHA-256")
    root = ET.fromstring(data)
    check(root.tag, "GraphPadPrismFile", "unqualified root")
    check(root.get("PrismXMLVersion"), "5.00", "version")
    refs = [ref.attrib["ID"] for ref in root.findall("TableSequence/Ref")]
    check((len(refs), len(set(refs))), (32, 32), "unique references")
    tables, cells = [], []
    positions = Counter()
    for no, table in enumerate(root.findall("Table"), 1):
        kind = table.attrib["TableType"]
        common = dict(file=source.name, table_no=no, table_id=table.attrib["ID"])
        where = f"table {no} {common['table_id']}"
        check(table.get("XFormat"), "none", where + " X format")
        check(table.findall("XColumn") + table.findall("XAdvancedColumn"), [], where + " X")
        role = {"OneWay": "value", "TwoWay": "replicate"}[kind]
        fmt = table.get("YFormat", "")
        check(fmt, "" if kind == "OneWay" else "replicates", where + " Y format")
        width = 1 if kind == "OneWay" else int(table.attrib["Replicates"])
        labels = [text(v) for v in table.findall("RowTitlesColumn/Subcolumn/d")]
        series = table.findall("YColumn")
        columns = []
        for j, y in enumerate(series, 1):
            subs = y.findall("Subcolumn")
            check((int(y.attrib["Subcolumns"]), len(subs)), (width, width), f"{where} Y{j}")
            for k, sub in enumerate(subs, 1):
                columns.append((j, title(y), k, title(sub), sub.findall("d")))
        height = max([len(labels)] + [len(col[-1]) for col in columns])
        start = len(cells)
        for i in range(height):
            label = labels[i] if i < len(labels) else ""
            for j, ytitle, k, subtitle, values in columns:
                node = values[i] if i < len(values) else None
                raw = text(node)
                state = "missing" if node is None else ("value" if raw.strip() else "empty")
                excluded = node is not None and node.get("Excluded", "").strip() in ("1", "true")
                cells.append(dict(
                    **common, row=i + 1, row_title=label, x_raw="", x_state="missing",
                    x_excluded=False, series_no=j, series_title=ytitle, sub_no=k,
                    sub_title=subtitle, role=role, raw=raw, state=state, excluded=excluded,
                ))
        emitted = cells[start:]
        positions[kind] += len(emitted)
        tables.append(dict(
            **common, sequence_no=refs.index(common["table_id"]) + 1, table_title=title(table),
            table_type=kind, x_format="none", x_title="", y_format=fmt,
            rows=height, series=len(series), width=width, roles="|".join([role] * width),
            status="ok", code="", output_rows=len(emitted),
            empty_y=sum(c["state"] != "value" for c in emitted),
            excluded_y=sum(c["excluded"] for c in emitted),
        ))
    check(Counter(t["table_type"] for t in tables), Counter(OneWay=29, TwoWay=3), "tables")
    check(positions, Counter(OneWay=661, TwoWay=82), "positions")
    check(Counter(c["state"] for c in cells), Counter(value=578, empty=7, missing=158), "states")
    return {"tables": tables, "cells": cells, "diagnostics": []}


if __name__ == "__main__":
    run_comparison(__doc__, reference, SHA256)
    print("PASS: Zenodo 5636841, 29 OneWay + 3 TwoWay tables, 743 positions. CSV and JSON match XML.")

#!/usr/bin/env python3
"""Annotate clinical Pango lineages using the wastewater project's mapping.


Example:
    python annotate_clinical_lineages.py clinical_report.csv
    python annotate_clinical_lineages.py clinical_report.csv --date-field first
"""

import argparse
import json
from pathlib import Path

import pandas as pd
from pango_aliasor.aliasor import Aliasor
from utils import get_parent_lineage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_csv", type=Path, help="Clinical report exported as CSV")
    parser.add_argument("--output", type=Path, default=None, help="Output CSV path")
    parser.add_argument(
        "--date-field", choices=("first", "last"), default="last",
        help="Which YYMMDD segment in taxon represents collection date (default: last)",
    )
    args = parser.parse_args()

    mapping_file = Path(__file__).resolve().parent.parent / "data" / "lineage_mapping.json"
    with mapping_file.open(encoding="utf-8") as fh:
        lineage_mapping = json.load(fh)

    df = pd.read_csv(args.input_csv, dtype={"taxon": "string", "lineage": "string"})
    missing = {"taxon", "lineage"} - set(df.columns)
    if missing:
        raise ValueError(f"Missing required columns: {', '.join(sorted(missing))}")

    aliasor = Aliasor()

    def expand_lineage(value):
        if pd.isna(value):
            return pd.NA
        value = value.strip()
        if not value or value.lower() in {"unassigned", "none", "nan"}:
            return pd.NA
        return aliasor.uncompress(value)

    df["uncompress_lineage"] = df["lineage"].map(expand_lineage)
    df["summarized_lineage"] = df["uncompress_lineage"].map(
        lambda x: get_parent_lineage(x, lineage_mapping)
        if isinstance(x, str) and x else "Unassigned"
    )

    # Example taxon: 230209-AVWRF29-UT-A01290-230224
    date_pattern = r"^(\d{6})-" if args.date_field == "first" else r"-(\d{6})$"
    date_text = df["taxon"].str.extract(date_pattern, expand=False)
    df["collection_date"] = pd.to_datetime(
        date_text, format="%y%m%d", errors="coerce"
    ).dt.strftime("%Y-%m-%d")

    output = args.output or args.input_csv.with_name(
        args.input_csv.stem + "_annotated.csv"
    )
    if output.resolve() == args.input_csv.resolve():
        raise ValueError("Output path must differ from input path")
    df.to_csv(output, index=False)
    print(f"Saved {len(df)} rows to {output}")
    invalid = df["collection_date"].isna().sum()
    if invalid:
        print(f"Warning: {invalid} row(s) have missing or invalid collection dates")
    print("Summarized lineages:")
    print(df["summarized_lineage"].value_counts(dropna=False).to_string())


if __name__ == "__main__":
    main()

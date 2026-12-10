"""Derive a LiveContainer build configuration without modifying the normal build."""

import argparse
import json
from pathlib import Path


def derive(source: Path, destination: Path) -> None:
    with source.open(encoding="utf-8") as f:
        config = json.load(f)
    if not isinstance(config, dict) or config.get("enable_icloud") is not True:
        raise ValueError("expected enable_icloud: true in the source configuration")
    config["enable_icloud"] = False
    # Exclusive creation also refuses aliases (symlink or hard link) of the input.
    with destination.open("x", encoding="utf-8") as f:
        json.dump(config, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        derive(args.source, args.destination)
    except (ValueError, OSError) as exc:
        parser.exit(1, f"{parser.prog}: {exc}\n")

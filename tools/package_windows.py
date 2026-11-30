#!/usr/bin/env python3
"""Export and package the portable Windows release using Godot."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parent.parent
NAME = "Alderfield-Farm-Windows-x64"
ENGINE_VERSION = "4.7.2.stable"
TEMPLATE = "windows_release_x86_64.exe"


def build(godot, template, output, environment):
    version = subprocess.check_output([godot, "--version"], env=environment, text=True).strip()
    if not version.startswith(ENGINE_VERSION):
        raise SystemExit(f"Use Godot {ENGINE_VERSION}. Found {version}.")
    if template is not None:
        data_key = "APPDATA" if os.name == "nt" else "XDG_DATA_HOME"
        app_directory = "Godot" if os.name == "nt" else "godot"
        dest = Path(environment[data_key], app_directory, "export_templates", ENGINE_VERSION)
        dest.mkdir(parents=True)
        shutil.copy2(template, dest / TEMPLATE)

    with tempfile.TemporaryDirectory(prefix="alderfield-package-", dir=output) as temporary:
        stage = Path(temporary, NAME)
        stage.mkdir()
        executable = stage / "Alderfield-Farm.exe"
        subprocess.run([godot, "--headless", "--editor", "--path", str(ROOT), "--import", "--quit"], env=environment, check=True)
        subprocess.run([godot, "--headless", "--path", str(ROOT), "--export-release", "Windows Desktop", str(executable)], env=environment, check=True)
        with executable.open("rb") as binary:
            if binary.read(2) != b"MZ":
                raise RuntimeError("Godot did not write a Windows executable.")
        shutil.copytree(ROOT / "game-data", stage / "game-data")
        shutil.copytree(ROOT / "third-party", stage / "third-party")
        for name in ("README.md", "EDITING.md", "CHANGELOG.md"):
            shutil.copy2(ROOT / name, stage / name)
        (stage / "START-HERE.txt").write_text(
            "ALDERFIELD FARM\n\nRun Alderfield-Farm.exe. Keep the game-data folder alongside it to edit the farm.\n"
            "Harvest the ripe starter crops, then open Barn to sell the goods.\n"
            "Settings > Files opens your local data and save folders.\n",
            encoding="utf-8",
        )
        archive = Path(temporary, f"{NAME}.zip")
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zipped:
            for file in sorted(stage.rglob("*")):
                if file.is_file():
                    zipped.write(file, file.relative_to(stage.parent))
        with zipfile.ZipFile(archive) as zipped:
            if zipped.testzip() is not None:
                raise RuntimeError("ZIP integrity check failed.")
        destination = output / archive.name
        archive.replace(destination)
        unpacked = output / NAME
        if unpacked.exists():
            shutil.rmtree(unpacked)
        stage.replace(unpacked)
        with destination.open("rb") as artifact:
            checksum = hashlib.file_digest(artifact, "sha256").hexdigest()
        (output / f"{NAME}.sha256").write_text(f"{checksum}  {destination.name}\n", encoding="utf-8")
        print(f"{destination} ({destination.stat().st_size:,} bytes)")
        print(f"SHA-256 {checksum}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--template", type=Path, help="Optional official Windows release template")
    parser.add_argument("--output", type=Path, default=ROOT / "dist")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    environment = os.environ.copy()
    if args.template is None:
        build(args.godot, None, output, environment)
    else:
        with tempfile.TemporaryDirectory(prefix="alderfield-godot-") as templates:
            environment["APPDATA" if os.name == "nt" else "XDG_DATA_HOME"] = templates
            build(args.godot, args.template.resolve(), output, environment)


if __name__ == "__main__":
    main()

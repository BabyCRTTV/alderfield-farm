#!/usr/bin/env python3
"""Fetch one pinned export template without downloading other platforms."""
import argparse
import hashlib
import io
from pathlib import Path
import shutil
import subprocess
import zipfile


TEMPLATE_ARCHIVE = (
    "https://godot-releases.nbg1.your-objectstorage.com/4.7.2-stable/"
    "Godot_v4.7.2-stable_export_templates.tpz"
)
ARCHIVE_BYTES = 1281349702
TEMPLATES = {
    "windows_release_x86_64.exe": "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562",
    "android_release.apk": "6d1bb2cfa126a1b1c87e064a35b3cbd181bef0ec784dec1efd1d64dffa8be6cb",
}


class RemoteTemplateArchive(io.RawIOBase):
    def __init__(self):
        self.offset = 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.offset

    def seek(self, offset, whence=0):
        bases = (0, self.offset, ARCHIVE_BYTES)
        self.offset = bases[whence] + offset
        return self.offset

    def read(self, size=-1):
        remaining = ARCHIVE_BYTES - self.offset
        size = remaining if size < 0 else min(remaining, size)
        if size <= 0:
            return b""
        range_end = self.offset + size - 1
        data = subprocess.check_output([
            "curl", "--fail", "--silent", "--show-error", "--retry", "2",
            "--max-time", "45", "--range", f"{self.offset}-{range_end}",
            f"{TEMPLATE_ARCHIVE}?range_start={self.offset}&range_len={size}",
        ])
        if len(data) != size:
            raise OSError("The template mirror returned an incomplete byte range.")
        self.offset += size
        return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--template", choices=TEMPLATES, default="windows_release_x86_64.exe")
    args = parser.parse_args()
    path = args.destination
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(".part")
    try:
        with zipfile.ZipFile(RemoteTemplateArchive()) as templates:
            with templates.open("templates/" + args.template) as original, temporary.open("wb") as extracted:
                shutil.copyfileobj(original, extracted, 4 * 1024 * 1024)
        with temporary.open("rb") as extracted:
            digest = hashlib.file_digest(extracted, "sha256").hexdigest()
        if digest != TEMPLATES[args.template]:
            raise OSError("The extracted template failed its SHA-256 check.")
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    main()

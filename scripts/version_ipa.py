"""Stamp an unsigned IPA with the release workflow's patch number."""

import os
import plistlib
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile


ipa = Path(sys.argv[1]).resolve()
plist = "Payload/LEDFunctionLab.app/Info.plist"
with ZipFile(ipa) as archive:
    info = plistlib.loads(archive.read(plist))

major, minor, *_ = info["CFBundleShortVersionString"].split(".")
version = f"{major}.{minor}.{int(os.environ['GITHUB_RUN_NUMBER'])}"
info["CFBundleShortVersionString"] = version

# Replace only the plist, preserving the executable and the rest of the tested IPA.
with TemporaryDirectory() as directory:
    path = Path(directory) / plist
    path.parent.mkdir(parents=True)
    path.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
    subprocess.run(["zip", "-q", ipa, plist], cwd=directory, check=True)

with ZipFile(ipa) as archive:
    assert plistlib.loads(archive.read(plist))["CFBundleShortVersionString"] == version
print(f"Release version: {version}")

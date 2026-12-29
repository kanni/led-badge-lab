"""Write the AltStore Classic / siboot source for the latest-build IPA."""

import json
import plistlib
import sys
from datetime import date
from pathlib import Path
from zipfile import ZipFile


site = "https://kanni.github.io/led-badge-lab/"
ipa = Path(sys.argv[1])
with ZipFile(ipa) as archive:
    plist = archive.getinfo("Payload/LEDFunctionLab.app/Info.plist")
    info = plistlib.loads(archive.read(plist))

release = info["CFBundleShortVersionString"]
build = info["CFBundleVersion"]
version = {
    "version": release,
    "buildVersion": build,
    "localizedDescription": f"Build {build}",
    "date": date(*plist.date_time[:3]).isoformat(),
    "minOSVersion": info["MinimumOSVersion"],
    "size": ipa.stat().st_size,
    "downloadURL": f"https://github.com/kanni/led-badge-lab/releases/download/latest-build/{ipa.name}?version={release}&build={build}",
}
app = {
    "name": info["CFBundleDisplayName"],
    "bundleIdentifier": info["CFBundleIdentifier"],
    "developerName": "Lukas (kanni)",
    "localizedDescription": "Design text, patterns and animations on your iPhone or iPad and send them to your LED badge over Bluetooth.",
    "iconURL": site + "icon.png",
    "versions": [version],
    "appPermissions": {
        "entitlements": [],
        "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
    },
}
print(json.dumps({"name": app["name"], "website": site, "apps": [app], "news": []}, indent=2))

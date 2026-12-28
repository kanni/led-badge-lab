#!/usr/bin/env python3
"""Turn the LED function lab web page into the copy bundled in the app.

    python3 scripts/patch_web.py [original.html]

Reads web-original/index.html unless another file is given, and writes
App/Resources/index.html. Stops with an error, writing nothing, if a piece of
the page it relies on has changed. The result still works in a browser.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "scripts" / "web"
SOURCE = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "web-original" / "index.html"
TARGET = ROOT / "App" / "Resources" / "index.html"


def fail(message):
    sys.exit(f"patch_web.py: {message}\nNothing was written.")


def swap(html, old, new, what):
    found = html.count(old)
    if found != 1:
        fail(f"expected exactly one place for '{what}', found {found}.\nLooked for: {old}")
    return html.replace(old, new)


def light_dark_fallback(html):
    """light-dark() needs iOS 17.5. Older versions get the same colours from a media query."""
    light, dark = [], []
    value = re.compile(r"light-dark\(([^(),]+),([^(),]+)\)")
    for selector, body in re.findall(r"([^{}]+)\{([^{}]*light-dark\([^{}]*)\}", html):
        selector = selector.split(">")[-1].strip()  # drop the markup before the first rule
        declarations = [d for d in body.split(";") if "light-dark(" in d]
        light.append(selector + "{" + ";".join(value.sub(r"\1", d) for d in declarations) + "}")
        dark.append(selector + "{" + ";".join(value.sub(r"\2", d) for d in declarations) + "}")
    if not light or "light-dark(" in "".join(light + dark):
        fail("the light-dark() colours were not understood.")
    if html.count("light-dark(") != sum(r.count(":") for r in light) - sum(r.split("{")[0].count(":") for r in light):
        fail("some light-dark() colours were missed.")
    return (
        "@supports not (color:light-dark(#000,#fff)){\n" + "\n".join(light)
        + "\n@media (prefers-color-scheme:dark){\n" + "\n".join(dark) + "\n}}\n"
    )


html = SOURCE.read_text(encoding="utf-8")
if "LabNative" in html:
    fail("this page is already patched. Use the original web page.")

shim = (WEB / "native_shim.js").read_text(encoding="utf-8")
glue = (WEB / "native_glue.js").read_text(encoding="utf-8")
css = (WEB / "native.css").read_text(encoding="utf-8") + light_dark_fallback(html)

# 1. The app's web view reaches under the home indicator. With this the page is told how
#    much room to leave there, through env(safe-area-inset-bottom).
html = swap(html, '<meta name="viewport" content="width=device-width,initial-scale=1">',
            '<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">', "viewport")
if html.count("env(safe-area-inset-bottom") < 2:
    fail("the send bar or the sheets no longer keep clear of the home indicator.")

# 2. Bridge and styles, after the page's own styles and before its script.
html = swap(html, "<script>\n/*CORE*/",
            f"<style>\n{css}</style>\n<script>\n{shim}</script>\n<script>\n/*CORE*/", "main script")

# 3. The app can always send.
html = swap(html, "canSend=!!navigator.bluetooth&&(", "nat=window.LabNative||null,canSend=!!nat||!!navigator.bluetooth&&(", "canSend")
html = swap(html, "if(!canSend){$('send').textContent=", glue + "if(!canSend){$('send').textContent=", "fallback button text")
html = swap(html, "$('send').onclick=async()=>{if(!canSend)return saveJson();",
            "$('send').onclick=async()=>{if(nat)return natSend();if(!canSend)return saveJson();", "send handler")

# 4. Size and format check in the browser path too.
html = swap(html, "try{say('Choose your badge in the list.",
            "try{const bad=badData(data);if(bad)throw Error(bad);say('Choose your badge in the list.", "browser send check")

# 5. Copy and save.
html = swap(html, "async function copy(t,ok){try{await navigator.clipboard.writeText(t);",
            "async function copy(t,ok){try{await(nat?nat.copy(t):navigator.clipboard.writeText(t));", "copy")
html = swap(html, "n+='.json';const t=bm();", "n+='.json';const t=bm();if(nat)return natSave(n,t);", "saveJson")

for needed in ("function encode(", "sending=false", 'id="status"', 'id="sendopts"', 'id="keepnote"', 'id="hint"', "message=(fs,g)=>["):
    if needed not in html:
        fail(f"the page no longer contains {needed!r}.")
outside = re.findall(r'(?:src|href)=["\']?(?:https?:)?//[^"\' >]+|url\(\s*["\']?(?:https?:)?//[^)]*|@import[^;]*', html)
if outside:
    fail(f"the page still loads something from the network: {outside}")

TARGET.parent.mkdir(parents=True, exist_ok=True)
TARGET.write_text(html, encoding="utf-8")
print(f"Wrote {TARGET} ({len(html.encode('utf-8'))} bytes)")

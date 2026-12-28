#!/usr/bin/env python3
"""Checks the patched page in Chromium with a stand-in for the app. Needs Playwright.

    python3 web-tests/test_page.py [folder for screenshots]
"""
import base64
import re
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
HTML = (ROOT / "App/Resources/index.html").read_text(encoding="utf-8")
CSP = re.search(r'"Content-Security-Policy": "([^"]+)"',
                (ROOT / "App/Sources/LabSchemeHandler.swift").read_text(encoding="utf-8")).group(1)
SHOTS = Path(sys.argv[1]) if len(sys.argv) > 1 else None
MOCK = """
window.posts=[];
window.webkit={messageHandlers:{ledlab:{postMessage:m=>window.posts.push(JSON.parse(JSON.stringify(m)))}}};
window.answer=(cmd,type,message='',code='')=>{const p=window.posts.filter(p=>p.cmd===cmd).pop();window.__ledLabEvent({id:p.id,type,message,code})};
"""
# Keeps a copy of what encode() returned, to compare with what reached the bridge.
SPY = ("function encode(", "function encode(...a){const r=encode0(...a);(window.encoded??=[]).push(Array.from(r));return r}function encode0(")
requests, problems = [], []


def open_page(browser, native=True, html=HTML, **options):
    page = browser.new_context(viewport={"width": 390, "height": 844}, **options).new_page()
    page.on("pageerror", lambda e: problems.append(str(e)))
    page.on("console", lambda m: problems.append(m.text) if m.type == "error" else None)

    def serve(route):
        if route.request.url.endswith("/index.html"):
            route.fulfill(body=html.replace(*SPY), headers={"Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": CSP})
        else:
            requests.append(route.request.url)
            route.abort()

    page.route("**/*", serve)
    if native:
        page.add_init_script(MOCK)
    page.goto("https://lab.test/index.html")
    page.wait_for_selector("[data-p]")
    return page


def check(name, ok):
    print(("ok    " if ok else "FAIL  ") + name)
    if not ok:
        problems.append(name)


with sync_playwright() as p:
    browser = p.chromium.launch()
    page = open_page(browser, device_scale_factor=2)
    status = lambda: page.inner_text("#status")
    count = lambda cmd: page.evaluate("c=>posts.filter(p=>p.cmd===c).length", cmd)
    ready = lambda: page.wait_for_function("!document.getElementById('send').disabled")
    cancel = page.get_by_role("button", name="Cancel")
    settings = page.get_by_role("button", name="Open Settings")

    check("button says Send to badge", page.inner_text("#send") == "Send to badge")
    check("the first view is calm", not page.is_visible("#adjust") and not page.is_visible("#adv") and not page.is_visible("#json")
          and page.locator("#quick input[type=range]:visible").count() == 3)
    check("Send is within reach", page.evaluate("(r=>r.top>0&&r.bottom<=innerHeight)(document.getElementById('send').getBoundingClientRect())"))
    check("page is told about the home indicator", "viewport-fit=cover" in page.get_attribute("meta[name=viewport]", "content"))
    check("Cancel and Open Settings start hidden", not cancel.is_visible() and not settings.is_visible())

    page.evaluate("()=>{const b=document.getElementById('send');b.click();b.click();b.onclick()}")
    check("three taps send once", count("send") == 1)
    sent = base64.b64decode(page.evaluate("posts.find(p=>p.cmd==='send').data"))
    check("bridge got encode() output", list(sent) == page.evaluate("encoded.at(-1)"))
    blocks = sum(int.from_bytes(sent[16 + 2 * i:18 + 2 * i], "big") for i in range(8))
    check(f"data is valid ({len(sent)} bytes)", sent[:4] == b"wang" and len(sent) % 16 == 0
          and 80 <= len(sent) <= 8192 and -(-(64 + blocks * 11) // 16) * 16 == len(sent))
    check("guard message is included", int.from_bytes(sent[18:20], "big") == 24)
    check("button is off, Cancel is on", page.is_disabled("#send") and cancel.is_visible())
    page.evaluate("answer('send','status','Sending 42%')")
    check("progress is shown", status() == "Sending 42%")
    page.evaluate("answer('send','done','All packets sent.')")
    ready()
    check("success is shown", status() == "All packets sent." and not cancel.is_visible())

    page.click("#send")
    page.evaluate("answer('send','error','Not allowed.','denied')")
    ready()
    check("denied offers Open Settings", status() == "Not allowed." and settings.is_visible())
    if SHOTS:
        page.screenshot(path=SHOTS / "native-denied.png")
    settings.click()
    check("Open Settings reaches the app", count("settings") == 1)

    page.click("#send")
    check("Open Settings hides on the next try", not settings.is_visible())
    cancel.click()
    check("Cancel reaches the app", count("cancel") == 1)
    page.evaluate("answer('send','error','Stopped. Nothing was sent.','cancelled')")
    ready()
    check("cancel is shown", status().startswith("Stopped") and not settings.is_visible())

    page.click("#more")
    check("Save JSON is in the save sheet", page.is_visible("#json"))
    page.click("#json")
    save = page.evaluate("posts.filter(p=>p.cmd==='save').pop()")
    check("save passes a name and JSON", save["name"].endswith(".json") and '"messages"' in save["text"])
    page.evaluate("answer('save','error','Not saved.','cancelled')")
    page.wait_for_function("document.getElementById('status').textContent.startsWith('Not saved')")
    page.click("#json")
    page.evaluate("answer('save','done')")
    page.wait_for_function("document.getElementById('status').textContent.startsWith('Done.')")
    page.click("#cjson")
    page.evaluate("answer('copy','done')")
    page.wait_for_function("document.getElementById('status').textContent==='JSON copied.'")
    check("Copy JSON goes to the app", '"messages"' in page.evaluate("posts.filter(p=>p.cmd==='copy').pop().text"))
    page.click("#code")
    check("editor copy goes to the app", page.evaluate("posts.filter(p=>p.cmd==='copy').pop().text").startswith("BADGE1:"))
    page.evaluate("answer('copy','done')")

    page.select_option("#pace", "careful")
    page.click("#share [data-close]")
    page.click("#send")
    check("Careful reaches the app", page.evaluate("posts.filter(p=>p.cmd==='send').pop().careful") is True)
    page.evaluate("answer('send','done','All packets sent.')")
    ready()

    page.click("#keep")
    page.reload()
    page.wait_for_selector("[data-p]")
    check("Careful survives a reload", page.input_value("#pace") == "careful")
    page.click("#kept")
    check("kept designs survive a reload", page.locator("#lib [data-f]").count() == 1)
    check("kept note names the app", page.inner_text("#keepnote") == "These stay in this app.")
    page.click("#lib [data-x]")
    page.click("#goneu")
    check("removing a kept design can be undone", page.locator("#lib [data-f]").count() == 1)
    page.click("#lib [data-close]")

    sizes = []
    for kind in ("pattern", "3d"):
        page.check(f"#kind [value='{kind}']", force=True)
        for i in range(page.locator("#strip [data-p]").count()):
            page.locator("#strip [data-p]").nth(i).click()
            page.click("#send")
            sizes.append(len(base64.b64decode(page.evaluate("posts.filter(p=>p.cmd==='send').pop().data"))))
            page.evaluate("answer('send','done','ok')")
            ready()
    check(f"all {len(sizes)} presets are within the limit (largest {max(sizes)})", len(sizes) > 40 and max(sizes) <= 8192)

    check("no sideways scrolling", page.evaluate("document.documentElement.scrollWidth<=innerWidth"))
    if SHOTS:
        page.evaluate("scrollTo(0,0)")
        page.screenshot(path=SHOTS / "native-top.png")
        page.set_viewport_size({"width": 844, "height": 340})
        page.wait_for_timeout(300)
        page.screenshot(path=SHOTS / "native-landscape.png")

    # The page as iOS before 17.5 sees it: no light-dark(), so the fallback colours apply.
    old_html = HTML.replace("@supports not (color:light-dark(#000,#fff))", "@supports (color:red)")
    old_html = re.sub(r"light-dark\([^()]*\)", "unknown(x)", old_html)
    for scheme, colour in (("light", "rgb(244, 242, 239)"), ("dark", "rgb(14, 13, 12)")):
        old = open_page(browser, html=old_html, color_scheme=scheme)
        check(f"older iOS colours, {scheme}", old.evaluate("getComputedStyle(document.body).backgroundColor") == colour)
        if SHOTS:
            old.screenshot(path=SHOTS / f"old-ios-{scheme}.png")

    plain = open_page(browser, native=False, accept_downloads=True)
    label = plain.inner_text("#send")
    expected = "Send to badge" if plain.evaluate("!!navigator.bluetooth") else "Save file for Badge Magic"
    check(f"browser without the app: '{label}'", label == expected)
    with plain.expect_download() as download:
        plain.evaluate("document.getElementById('json').click()")
    check("browser without the app still saves", download.value.suggested_filename.endswith(".json"))
    check("browser without the app has no Cancel", plain.get_by_role("button", name="Cancel", include_hidden=True).count() == 0)
    # The page's own Web Bluetooth path, with a stand-in badge.
    web = browser.new_context().new_page()
    web.add_init_script("""window.got=[];const ch={properties:{write:true},writeValueWithResponse:async b=>{got.push(...b)}};
      Object.defineProperty(navigator,'bluetooth',{value:{requestDevice:async()=>({gatt:{connect:async()=>({getPrimaryService:async()=>({getCharacteristic:async()=>ch})}),disconnect(){}}})}});""")
    web.route("**/*", lambda r: r.fulfill(body=HTML.replace(*SPY), content_type="text/html"))
    web.goto("https://lab.test/index.html")
    web.click("#send")
    web.wait_for_function("document.getElementById('status').textContent==='All packets sent.'", timeout=60000)
    check("Web Bluetooth path still works", web.evaluate("got") == web.evaluate("encoded.at(-1)"))
    browser.close()

check(f"no network requests {requests}", not [r for r in requests if not r.endswith("favicon.ico")])
check(f"no page errors {problems}", not problems)
sys.exit(1 if problems else 0)

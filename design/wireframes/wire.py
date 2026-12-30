#!/usr/bin/env python3
"""Wireframes of the app's screens, for deciding structure before anything is built.

Usage: python3 design/wireframes/wire.py [out-folder]
Reads screens.py, writes one sheet.html with every screen side by side, and one
artboard file per screen. render.js turns sheet.html into sheet.png in a second or two.
The boxes are deliberately plain: they show what is where, not how it looks.
"""
import html, json, os, sys

INK, LINE, FILL, PAPER, PICK = "#1d1d1f", "#8e8e93", "#e9e9ec", "#ffffff", "#0a5fd8"
FONT = "font: 500 11px/1.2 -apple-system, 'Helvetica Neue', Arial, sans-serif"


def _box(label, height, flex="1", picked=False, fill=FILL, dashed=False, note=""):
    edge = f"2px solid {PICK}" if picked else f"1px {'dashed' if dashed else 'solid'} {LINE}"
    colour = PICK if picked else INK
    small = f'<span style="font-size: 9px; color: #5c5c61">{html.escape(note)}</span>' if note else ""
    return (f'<div style="flex: {flex}; min-width: 0; height: {height}px; box-sizing: border-box; border: {edge}; '
            f'border-radius: 6px; background: {fill}; color: {colour}; {FONT}; display: flex; flex-direction: column; '
            f'align-items: center; justify-content: center; gap: 3px; text-align: center; padding: 0 3px; overflow: hidden">'
            f'<span>{html.escape(label)}</span>{small}</div>')


def _row(items, gap=6):
    return f'<div style="display: flex; gap: {gap}px">{"".join(items)}</div>'


def _zone(name, inner):
    """One zone of a screen, with its name in the margin."""
    tag = (f'<div style="position: absolute; left: -92px; width: 84px; top: 50%; transform: translateY(-50%); text-align: right; '
           f'font: 600 9px/1.1 -apple-system, Arial, sans-serif; letter-spacing: 0.4px; color: #5c5c61; text-transform: uppercase">'
           f'{html.escape(name)}</div>') if name else ""
    return f'<div style="position: relative">{tag}{inner}</div>'


# The parts a screen is made of. Each returns the HTML of one zone.

def bar(title, left=(), right=(), zone="top bar"):
    side = lambda keys: "".join(_box(k, 34, "0 0 34px") for k in keys)
    return _zone(zone, f'<div style="display: flex; align-items: center; gap: 6px; height: 34px">'
                 f'<div style="display: flex; gap: 6px; width: 80px">{side(left)}</div>'
                 f'<div style="flex: 1; text-align: center; font: 700 13px -apple-system, Arial, sans-serif; color: {INK}">{html.escape(title)}</div>'
                 f'<div style="display: flex; gap: 6px; width: 80px; justify-content: flex-end">{side(right)}</div></div>')


def area(label, height, zone="", note=""):
    return _zone(zone, _box(label, height, fill="#d9d9de", note=note))


def keys(labels, picked=None, zone="", height=34, widths=None):
    widths = widths or {}
    return _zone(zone, _row([_box(l, height, widths.get(l, "1"), picked=(l == picked)) for l in labels], gap=4))


def knobs(labels, zone="knobs"):
    one = lambda l: (f'<div style="flex: 1; display: flex; flex-direction: column; align-items: center; gap: 4px; {FONT}; color: {INK}">'
                     f'<div style="width: 40px; height: 40px; border-radius: 50%; border: 1px solid {LINE}; background: {FILL}"></div>'
                     f'<span>{html.escape(l)}</span></div>')
    return _zone(zone, f'<div style="display: flex; border: 1px solid {LINE}; border-radius: 8px; padding: 8px 2px">{"".join(one(l) for l in labels)}</div>')


def group(title, parts, zone=""):
    head = f'<div style="font: 600 9px -apple-system, Arial, sans-serif; color: #5c5c61; text-transform: uppercase">{html.escape(title)}</div>' if title else ""
    inner = "".join(p.replace("left: -92px", "left: -101px") for p in parts)
    return _zone(zone, f'<div style="border: 1px solid {LINE}; border-radius: 8px; padding: 8px; display: flex; flex-direction: column; gap: 6px">{head}{inner}</div>')


def text(words):
    return f'<div style="font: 400 10.5px/1.35 -apple-system, Arial, sans-serif; color: #5c5c61; padding: 0 2px">{html.escape(words)}</div>'


def tiles(count, columns=3, picked=None, zone="tiles"):
    cells = "".join(_box(f"tile {i + 1}", 58, picked=(i == picked)) for i in range(count))
    return _zone(zone, f'<div style="display: grid; grid-template-columns: repeat({columns}, minmax(0, 1fr)); gap: 6px">{cells}</div>')


def stack(layers, picked=None, zone="layer stack", height=40, add=True):
    """The layers as a pile, front layer on top: eye, small picture, name, blend, and a handle to drag."""
    rows = []
    for name, blend in layers:
        on = name == picked
        edge = f"2px solid {PICK}" if on else f"1px solid {LINE}"
        cell = lambda w, t: (f'<div style="flex: 0 0 {w}px; height: {height - 12}px; border: 1px solid {LINE}; border-radius: 4px; background: #d9d9de; '
                             f'display: flex; align-items: center; justify-content: center; font-size: 9px">{t}</div>')
        rows.append(f'<div style="height: {height}px; box-sizing: border-box; border: {edge}; border-radius: 6px; background: {FILL}; {FONT}; '
                    f'color: {PICK if on else INK}; display: flex; align-items: center; gap: 6px; padding: 0 6px">'
                    f'{cell(26, "eye")}{cell(70, "picture")}<span style="flex: 1; text-align: left">{html.escape(name)}</span>'
                    f'<span style="font-size: 9px; color: #5c5c61">{html.escape(blend)}</span>{cell(22, "≡")}</div>')
    if add:
        rows.append(f'<div style="height: {height - 8}px; box-sizing: border-box; border: 1px dashed {LINE}; border-radius: 6px; {FONT}; color: {INK}; '
                    f'display: flex; align-items: center; justify-content: center">+ ADD LAYER</div>')
    return _zone(zone, f'<div style="display: flex; flex-direction: column; gap: 4px">{"".join(rows)}</div>')


def send(status="status line", label="SEND", zone="send bar", beside=()):
    """The status line and the send key. `beside` puts keys left of it in the same row."""
    left = "".join(_box(k, 46, "0 0 96px") for k in beside)
    return _zone(zone, f'<div style="display: flex; flex-direction: column; gap: 5px">{text(status)}<div style="display: flex; gap: 6px">{left}'
                 f'<div style="flex: 1; height: 46px; border-radius: 8px; background: {INK}; color: #fff; display: flex; align-items: center; '
                 f'justify-content: center; font: 700 13px -apple-system, Arial, sans-serif">{html.escape(label)}</div></div></div>')


def tabs(labels, picked, zone="tab bar"):
    return ("<!--push-->" + _zone(zone, f'<div style="margin: 0 -10px; padding: 8px 10px 22px; border-top: 1px solid {LINE}; background: #f4f4f6">'
            + _row([_box(l, 42, picked=(l == picked)) for l in labels]) + '</div>'))


def tabbar(labels, picked, centre="", zone="tab bar"):
    """A tab bar as iOS has it: an icon above each name. `centre` puts one raised key with its lamp in the middle."""
    def tab(label):
        colour = PICK if label == picked else INK
        return (f'<div style="flex: 1; display: flex; flex-direction: column; align-items: center; gap: 3px; {FONT}; font-size: 9.5px; color: {colour}">'
                f'<div style="width: 22px; height: 22px; border-radius: 6px; border: 1.5px solid {colour}"></div><span>{html.escape(label)}</span></div>')
    cells = [tab(l) for l in labels]
    if centre:
        lamp = (f'<span style="width: 14px; height: 14px; box-sizing: border-box; border-radius: 50%; border: 2px solid #fff; display: flex; '
                f'align-items: center; justify-content: center"><span style="width: 6px; height: 6px; border-radius: 50%; background: #fff"></span></span>')
        key = (f'<div style="flex: 0 0 124px; display: flex; justify-content: center"><div style="width: 116px; height: 58px; margin-top: -18px; border-radius: 12px; '
               f'background: {INK}; color: #fff; border: 4px solid {PAPER}; box-shadow: 0 0 0 1px {LINE}; display: flex; align-items: center; justify-content: center; '
               f'gap: 8px; font: 700 13px -apple-system, Arial, sans-serif">{lamp}{html.escape(centre)}</div></div>')
        cells.insert(len(cells) // 2, key)
    return ("<!--push-->" + _zone(zone, f'<div style="margin: 0 -10px; padding: 8px 10px 22px; border-top: 1px solid {LINE}; background: #f4f4f6; display: flex; '
            f'align-items: flex-start">{"".join(cells)}</div>'))


def drawer(layers, picked=None, is_open=True, zone="layer drawer"):
    """The layers as a drawer that slides out from behind the badge. Closed, only its tab sticks out."""
    grip = lambda words: (f'<div style="align-self: center; width: 120px; height: 18px; margin-top: -1px; border: 1px solid {LINE}; border-top: 0; border-radius: 0 0 9px 9px; '
                          f'background: {FILL}; {FONT}; font-size: 9px; color: {INK}; display: flex; align-items: center; justify-content: center">{html.escape(words)}</div>')
    if not is_open:
        return _zone(zone, f'<div style="display: flex; flex-direction: column; margin-top: -8px">{grip("▾ " + str(len(layers)) + " LAYERS")}</div>')
    pile = stack(layers, picked=picked, zone="", height=34, add=False)
    return _zone(zone, f'<div style="display: flex; flex-direction: column; margin-top: -8px"><div style="border: 1px solid {LINE}; border-top: 0; '
                 f'border-radius: 0 0 8px 8px; background: #f4f4f6; padding: 8px 6px 6px">{pile}</div>{grip("▴  + LAYER")}</div>')


def rail(layers, picked=None, is_open=False, left="KEEP", right="SHARE", zone="badge rail"):
    """A rail fixed under the badge: a key at each end, and between them the pull of the layer drawer.
    Open, the pile hangs below the rail."""
    side = lambda label: _box(label, 24, "0 0 58px")
    pull = _box(("▴  " if is_open else "▾  ") + f"{len(layers)} LAYERS", 24, "0 0 120px")
    bar = (f'<div style="margin-top: -8px; display: flex; align-items: center; justify-content: space-between; border: 1px solid {LINE}; border-top: 0; '
           f'border-radius: 0 0 8px 8px; background: #f4f4f6; padding: 5px 6px">{side(left)}{pull}{side(right)}</div>')
    if not is_open:
        return _zone(zone, bar)
    pile = stack(layers, picked=picked, zone="", height=34, add=True)
    return _zone(zone, f'{bar}<div style="margin: 0 10px; border: 1px solid {LINE}; border-top: 0; border-radius: 0 0 8px 8px; background: #f4f4f6; padding: 6px">{pile}</div>')


def sheet(title, parts, zone="sheet"):
    head = (f'<div style="display: flex; align-items: center"><div style="flex: 1; font: 700 12px -apple-system, Arial, sans-serif; color: {INK}">'
            f'{html.escape(title)}</div>{_box("DONE", 32, "0 0 60px")}</div>')
    return "<!--fill-->" + _zone(zone, f'<div style="margin: 0 -10px; height: 100%; box-sizing: border-box; border: 1px solid {LINE}; border-bottom: 0; '
                                 f'border-radius: 16px 16px 0 0; background: {PAPER}; box-shadow: 0 -6px 18px rgba(0,0,0,0.18); padding: 12px 10px 0; '
                                 f'display: flex; flex-direction: column; gap: 8px">{head}{"".join(parts)}</div>')


def screen(parts, width=390, height=844):
    out = []
    for part in parts:
        if part.startswith("<!--push-->"):
            out.append('<div style="flex: 1"></div>' + part)
        elif part.startswith("<!--fill-->"):
            out.append(f'<div style="flex: 1; min-height: 0">{part}</div>')
        else:
            out.append(part)
    return (f'<div style="width: {width}px; height: {height}px; box-sizing: border-box; background: {PAPER}; padding: 50px 10px 0; '
            f'display: flex; flex-direction: column; gap: 8px; overflow: hidden">{"".join(out)}</div>')


ARTBOARD = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
body{{margin:0}}
</style>
</helmet>
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
"""


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "out")
    os.makedirs(os.path.join(out, "project"), exist_ok=True)
    sys.path.insert(0, here)
    import screens
    frames, boards, order = [], {}, []
    for index, (name, title, parts) in enumerate(screens.SCREENS):
        body = screen(parts)
        frames.append(f'<figure style="margin: 0"><figcaption style="font: 700 13px -apple-system, Arial, sans-serif; color: {INK}; '
                      f'padding: 0 0 8px">{index + 1}. {html.escape(title)}</figcaption>'
                      f'<div style="border: 1px solid {LINE}; border-radius: 28px; background: {PAPER}; width: 390px">{body.replace("overflow: hidden", "overflow: visible; background: none", 1)}</div></figure>')
        with open(os.path.join(out, "project", name + ".dc.html"), "w") as file:
            file.write(ARTBOARD.format(title=html.escape(title), body=body))
        boards[name + ".dc.html"] = {"x": (index % screens.COLUMNS) * 500, "y": (index // screens.COLUMNS) * 1000, "w": 390, "h": 844, "title": title, "radius": 28}
        order.append(name + ".dc.html")
    with open(os.path.join(out, "sheet.html"), "w") as file:
        file.write(f'<body style="margin: 0; background: #f4f4f6; display: grid; grid-template-columns: repeat({screens.COLUMNS}, 390px); '
                   f'gap: 40px 110px; padding: 30px 30px 30px 120px; width: max-content">{"".join(frames)}</body>')
    with open(os.path.join(out, "boards.json"), "w") as file:
        json.dump({"boards": boards, "order": order}, file, indent=1)
    print(f"{len(order)} screens in {out}")


if __name__ == "__main__":
    main()

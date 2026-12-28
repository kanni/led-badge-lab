# Brief for the concept pictures

LED Lab is an iPhone/iPad app that makes animations for a 44 x 11 Bluetooth LED name badge.
We are investigating a fully skeuomorphic rebuild: the app as a piece of hardware, like a synthesizer or a VST plugin.
Each concept is ONE high-fidelity picture of the main screen in portrait, 1179 x 2556 px (iPhone, 393 x 852 pt at 3x),
full bleed (the screen IS the device front; leave about 59 pt at the top free of controls for the status bar and
Dynamic Island, and 34 pt at the bottom for the home indicator; material may run under them).

## Quality bar
The owner's references are 2011-era iOS icons: a gauge with a thick brushed-metal ring and a glowing red needle;
a yellow moulded-plastic stopwatch with ribs and rubber buttons; an embossed ball on asphalt; a clock radio with a
polished frame, black glass and faintly visible unlit segments. Their reaction to simple designs was "way too simple".
So: real materials, light from ONE direction (top left), contact shadows and ambient occlusion, bevels and chamfers
that catch light, fine surface texture (brushing, grain, moulding), crisp engraved or printed labels, screws only
where a real product would have them, glowing lamps that light their surroundings, glass with believable reflections.
Borrow the craft, never the objects: do not copy any real product or brand; no logos of real makers.
See docs/icon.png for the badge and for the level of craft already reached in this project.

## The real badge (appears as the live preview on the panel)
Slim matte black plastic frame with a stepped edge, plexiglass cover with a thin bright bevel line, 44 x 11 small
rectangular LED chips leaning about 30 degrees to the right, yellow when lit (default), with glow; unlit chips faintly visible.
design/icons/studio_and_fabric.py renders exactly this in Blender and can be mined for materials and geometry.
Show a real pattern on it (for example the output of a spiral or plasma; you may compute any nice 44 x 11 pattern).

## What the screen must contain (same for all concepts, so they can be compared)
1. Live badge preview (all 44 x 11 LEDs visible, as wide as the screen allows).
2. The instrument display, the centre of the screen and its largest element: a scope-like display showing
   - the CURVE: one period of a waveform as a glowing trace on a graticule, which the user shapes with a finger;
   - a horizontal dashed LEVEL line across it; the parts of the curve above the level are emphasised (they are "lit");
   - the FIELD: the 2D brightness field (about 88 x 22 cells, heat colours in the LED colour) that the curve
     produces, so that curve -> field -> LEDs reads as cause and effect. The field and the curve share the display.
3. Preset selector: a small text display with the preset name (e.g. "SPIRAL PLASMA"), previous / next, and RANDOM.
4. Five rotary controls, large enough for a thumb (at least 56 pt across, the main ones bigger):
   SHAPE (stepped selector: LINES, RINGS, RAYS, SPIRAL, CHECKS, PLASMA, CELLS), SIZE, AMOUNT, SPEED, ANGLE.
   Each with a clear pointer and scale; labels engraved or printed.
5. Modifier switches with a lamp each, some on, some off: MIRROR, TWIST, RIPPLE, PULSE, INVERT.
   And a small 4-position output selector: SOLID / OUTLINE / BANDS / DITHER.
6. Mode selector PATTERN / 3D / TEXT (pattern active).
7. Small buttons: UNDO, REDO, DESIGNS (the user's saved designs), MORE (settings, share, export).
8. A big SEND button (sends to the badge by Bluetooth) with a status lamp.
Everything must stay usable: targets at least 44 pt, labels readable (no label under about 9 pt), strong contrast.

## How to make it
Python 3.13 with bpy 5.3 (Blender as a module), numpy and Pillow are installed. Playwright with Chromium is
pre-installed for node (require('playwright'), chromium.launch() with no options; do not install it) if you prefer
to compose in HTML/SVG. A good route: build the whole front panel as one Blender scene with an orthographic camera
straight on (true shared lighting and shadows), render with Cycles on the CPU, then add text labels, the display
contents and glows in a compositing step with Pillow/numpy (or model engraved text as geometry). Another route:
render parts (knob, switch, panel texture) in Blender and compose them. Pure flat vector drawing will not reach the bar.
The machine has 4 cores shared with other agents: set Cycles to 2 threads, iterate at a third of the size and
low samples, use denoising, and keep single renders under about 4 minutes; do the final at full size.
Fonts on this machine: Inter, JetBrains Mono, DejaVu (all open licences). Generate all textures procedurally.
No third-party artwork, photos or logos. Fixed random seeds, so the picture can be rebuilt.

## Deliver
In your own folder only (design/skeuo/concept-<letter>/): the program(s) that build the picture, `main.jpg`
(1179 x 2556), and optionally one close-up crop `detail.png` showing the craft at full size.
LOOK at your renders with the Read tool at every step and be your own harsh critic against the quality bar;
iterate at least three rounds. Do not commit, do not touch files outside your folder.
Final report: what the concept is in three sentences, where it is weak, and how its parts would be turned into
app assets (which layers rotate, which are fixed, what is drawn live).

## Added by the owner: one colour
The app gets ONE colour setting (yellow, red, green, blue, purple, white). It sets the LED colour, the app icon
colour and every light on the panel: scope trace and field, lamps, lit buttons, glowing pointers, the SEND lamp.
So all emitted light in a concept uses this one colour, and no second light colour appears. Materials stay neutral
enough to carry all six colours. Each concept shows yellow in `main.jpg` and one more colour in `alt.jpg`.

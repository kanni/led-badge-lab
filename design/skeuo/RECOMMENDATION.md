# LED Lab as an instrument: recommendation

State: end of the investigation. Nothing in the app has been changed yet.

## What was made

- `prototype/index.html`: a clickable web prototype that runs the real pattern engine (taken from the old web
  version), the 3D engine and a port of the text engine. `prototype/NOTES.md` holds the exact definitions.
- `concept-a`, `concept-b`, `concept-c`: three rendered pictures of the main screen (Blender), each in yellow and blue,
  with the programs that build them.
- An independent review of all of it. Its main points are folded in below.

## Decision by the owner so far

- The look of the **prototype** is the one to build: dark panel, black glass, everything that glows in one colour.
  A simpler iOS app style, not a full hardware imitation. The rendered concepts are kept as reference only.
- **One colour setting** (yellow, red, green, blue, purple, white) sets the LEDs, every light in the interface and the
  colour of the app icon. The settings keep the choice of icon design (four) next to it.
- Presets need an **overview with moving previews**. **3D and Text** stay full modes.

## The screen (iPhone, portrait, top to bottom)

1. Badge preview.
2. One display: the field (the brightness the curve produces) directly under the badge with the same columns, and
   below it the curve with the level line. The curve gets the most room: it is the drawing surface.
3. Wave keys: sine, triangle, saw, square, pulse, steps, and SMOOTH.
4. Five knobs: SHAPE (larger, stepped), SIZE, AMOUNT, SPEED, ANGLE. Name and value are drawn live under each, because
   their meaning changes with the mode.
5. Six lamp keys: MIRROR, TWIST, RIPPLE, PULSE, INVERT, OUTPUT.
6. Preset strip: previous, name (tap opens the overview), next, RANDOM, UNDO, MORE.
7. PATTERN / 3D / TEXT and a wide SEND key with the link lamp.

On the smallest iPhone (375 x 667) the order stays, the field shrinks to a strip and the knobs get smaller.
On iPad and in landscape: badge and display on the left, controls on the right.

Cut from the prototype, as the review advised (few and good): the three touch modes (brush only), the point count
(fixed at 24), KEEP, WAVE/TONE, RESET, the scan dots, the timing read-out, and the technical captions.

## What "shaping the curve" means

- A design gets one optional curve: 24 values from -1 to 1, one period, joined smoothly without overshoot.
- A new formula function `wav(p)` reads it. A layer that uses it sweeps the curve over the badge: as lines, rings,
  rays, a spiral, diamonds, boxes, checks, plasma or cells. That is what the SHAPE knob chooses.
- The finger works as a soft brush: it pulls the curve towards itself and the neighbours follow, so careless strokes
  still give a clean curve. One stroke is one undo step.
- The level line is on the same plot; the part of the curve above it is what lights up. The level stays where it is
  while drawing, and is corrected once on lifting the finger only if the badge went dark or full.
- Existing presets: layers built on a sine (wave, rings, rays, scope) take the curve in place of the sine when the
  curve is first touched. With a sine curve they look as before (0 to 2 of 484 LEDs differed in the prototype).
  Presets without such a layer (Contours, Bit rain, Membrane, Pulse, Orbit) show their signal as a moving trace that
  cannot be shaped; only the level can be dragged.
- New instrument presets start in "dithered shades", because there the whole curve is visible as brightness. With
  "above the level" only the crossings show.

## Controls and what they do in the engine

| Control | Pattern | 3D | Text |
|---|---|---|---|
| Display | curve, level, field | turn pad: drag to turn the shape | text tape with the badge window; drag to scrub |
| Key row | wave shapes, SMOOTH | the 11 motions | the 7 movements |
| SHAPE | geometry of the curve layer | 22 shapes | 18 fonts |
| SIZE | zoom | size | layout: two lines, one line, double height, double width |
| AMOUNT | share of lit LEDs (tunes the level) | copies 1 to 5 | letter spacing |
| SPEED | badge speed; moment when still | same | same |
| ANGLE | rotation | roll | not shown |
| MIRROR | symmetry: off, left-right, four sides, kaleidoscope | mirror | not shown |
| TWIST | turns per loop | turn about the view axis | not shown |
| RIPPLE | a noise layer that bends the others | wobble | not shown |
| PULSE | breathing size (new, optional setting) | pulse | not shown |
| INVERT | swap light and dark | same | same |
| OUTPUT | above level, outline, bands, dither | surface and far edges | not shown |

Controls without a job in a mode are removed from the panel in that mode, not greyed out.

## Everything else stays reachable

- Overview: a sheet under the fixed badge. First **My Designs**, then presets; tapping loads and the sheet stays open
  so that presets can be tried one after another. Tabs for the three modes.
- MORE: keep this design, share and Badge Magic export, copy for the web editor, settings (colour, icon design,
  sending fast or careful), and **deep editing**: layers, formulas, output, space, time, 3D details, text options.
  Deep editing reuses today's screens in the dark style at first.
- SEND shows the Bluetooth states and errors in the display, and the badge picker when needed. The Bluetooth code and
  the 8192 byte limit are not touched.

## Technique

- All drawn in SwiftUI (Canvas, shapes, gradients, blur for glow). No rendered pictures, so the app does not grow.
- Knobs: drag up or sideways, about 200 points for the full range, finer when the finger moves away across the
  drag direction, double tap resets, value shown in the display while turning. Haptic ticks on stepped knobs and at
  the ends.
- Redraw only what changed; the animation timer runs only while something moves.
- Accessibility: every knob is adjustable with VoiceOver with a spoken value; the curve gets the wave keys and SMOOTH
  as its accessible actions; on and off never rely on colour alone (lamp shape and position, important for white);
  Reduce Motion pauses the preview; labels use the large content viewer.

## Engine changes (Foundation only, tested here on Linux)

- `PatternSettings.curve: [Double]?` (absent in old designs, so their files and the golden data stay identical).
- `wav` in the formula language, with the curve passed in next to the variables.
- The cleaner accepts a curve of exactly 24 finite values from -1 to 1.
- Optional pulse depth for patterns.
- An older app version opens a design with a curve as its plain sine version.

## Risks

1. Drawing under a finger has only been simulated. This decides everything and is the first thing to try on a phone.
2. The curve does nothing visible in "above the level" unless it crosses the level; the defaults must hide that.
3. Small type and fixed layout against Dynamic Type; one colour against colour-blind use and the white setting.
4. Three modes share one panel: the remapped knobs must stay obvious.
5. Frame rate with glow and many moving previews in the overview has not been measured on a phone.

## Build steps

1. Engine: curve, `wav`, cleaner, tests. Checked on Linux.
2. Workflow for the `skeuomorphic` branch with its own prerelease, separate from the two existing ones.
3. Centre first: badge, field, curve with brush, level, one knob with haptics. Build, screenshots, try on the phone.
4. Remaining knobs and lamp keys, wave keys, preset strip, undo.
5. Overview with My Designs.
6. 3D and Text panels.
7. SEND with all states, MORE, settings with the one colour, deep editing in the dark style.
8. iPad and landscape, accessibility pass, README and screenshots.

# LED Lab instrument prototype: notes

`index.html` is one self-contained file (about 264 KB, of which 158 KB are the 18 pixel fonts; no requests). Open it on the phone in portrait.
Checked with Playwright (Chromium, touch emulation) at 393x852, 393x700 and 375x667, in all three modes and with the
preset browser open: no console errors, no page scroll.
It was **not** tried on a real iPhone or by a human finger; everything below about "feel" comes from
simulated strokes and from looking at the results, so treat it as a hypothesis to test by hand.

## What is on the screen (top to bottom), PATTERN mode

0. Top row: PATTERN / 3D / TEXT mode keys and the COLOR key. See "The three modes" below for 3D and TEXT.

1. Badge: 44x11 leaning chips, plays at the badge frame rates (speed table x 2.5, 40 frames per loop).
2. Field: the brightness field, 88x22, same width as the badge so columns line up. It runs at continuous time
   (smooth), the badge at whole frames. Parts that are lit are bright, the rest is dimmed. The thin white line is the
   marked row (row 5).
3. Plot: one period of the curve as a glowing trace; dashed level line with a fader tag in the right gutter;
   the lit part of the curve glows and is filled; white dots = where the 44 LEDs of the marked row sit on the
   curve right now (the two centre LEDs are larger).
4. Wave keys (sine, triangle, saw, square, pulse, steps, random): tap morphs to the shape (170 ms), dragging
   upwards from a key blends the current curve towards it.
5. Tool keys: TOUCH (brush / draw / handles), points (16 / 24 / 32), SMOOTH (hold repeats), RESET,
   KEEP (level / amount while drawing), WAVE/TONE (only for presets from the app).
6. Knobs: SHAPE, SIZE, AMOUNT, SPEED, ANGLE.
7. Switches: MIRROR, TWIST, RIPPLE, PULSE, INVERT, OUTPUT.
8. Preset strip: previous, name, next, RANDOM, UNDO, REDO (80 steps, one per finished gesture).
   Tapping the name display opens the preset browser.

## The curve model, exactly (for the Swift port)

### Table and interpolation

- One table per design: `curve`, N values in [-1, 1], N = 16, 24 or 32 (24 is the default), stored rounded to 3 decimals.
- Value i sits at phase `(i + 0.5) / N`.
- Interpolation: cubic Hermite with Steffen's monotone tangents (no overshoot; a flat run stays flat;
  for a sine it equals Catmull-Rom):
  `d0 = c[i] - c[i-1]`, `d1 = c[i+1] - c[i]`,
  `m[i] = 0` if `d0 * d1 <= 0`, else `sign(d0) * min(2|d0|, 2|d1|, |d0 + d1| / 2)`.
  For phase p: `f = p * N - 0.5`, `i = floor(f)`, `u = f - i`,
  `y = (2u^3 - 3u^2 + 1) c[i] + (u^3 - 2u^2 + u) m[i] + (-2u^3 + 3u^2) c[i+1] + (u^3 - u^2) m[i+1]`, clamped to [-1, 1].
- Periodic use (the wave): indices wrap modulo N.
- Non-periodic use (the tone curve): indices are clamped, `f` is clamped to [0, N-1], and at the two ends the
  missing difference is replaced by the existing one (`d0 = d1` at i = 0, `d1 = d0` at i = N-1), so a straight
  line is reproduced exactly.
- The prototype bakes the table into 1025 samples and reads it with linear interpolation. Rebake on every edit (cheap).

### Use 1: the curve is the carrier (this is the main model)

- New formula function `wav(p)`: period 1, `wav(p) = curve(p - floor(p))`. It reads the design's one table.
- Instrument patches are ONE ordinary layer (op Add, amount 1) whose source calls `wav`. The rest of the chain is
  untouched: position, rotation, spin, zoom, symmetry, bend layers, layer ops, gain, level, mode.
  A sine curve reproduces today's sine layers.

| Shape | Source | a, b, c, d |
|---|---|---|
| Lines | `wav((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t + d)` (today's `ramp` with wav for saw) | 16, 0, 1, 0 |
| Rings | `wav(hypot(x - c, y*d)/a - b*t)` | 12, 1, 0, 1 |
| Rays | `wav(a*atan2(y, x - c)/tau - b*t)` | 3, 1, 0, 0 |
| Spiral | `wav(a*atan2(y, x)/tau + hypot(x, y)/c - b*t)` | 2, 1, 14, 0 |
| Diamonds | `wav((abs(x) + abs(y)*d)/a - b*t)` | 12, 1, 0, 1.5 |
| Boxes | `wav(max(abs(x), abs(y)*d)/a - b*t)` | 10, 1, 0, 2 |
| Checks | `wav((floor((x + .25)/a) + floor((y + .25)/b))/d - c*t)` | 5.5, 5.5, 1, 2 |
| Plasma | `wav(c*noise(x/a + 31, y/b, 2*t, 2) + d*t)` | 9, 4.5, 3, 1 |
| Cells | `wav(cells(x/a + 3, y/a, c*t)*d - b*t)` | 8, 1, 1, 2 |

- "Replace the carrier" for presets from the app: when a layer still has its stock source, swap it:

| Layer | Stock | With the curve |
|---|---|---|
| wave | `sin(tau*((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t) + d)` | `wav((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t + d/tau)` |
| rings | `sin(tau*(hypot(x - c, y*d)/a - b*t))` | `wav(hypot(x - c, y*d)/a - b*t)` |
| rays | `sin(a*atan2(y, x - c) + d*hypot(x - c, y)/5 - tau*b*t)` | `wav((a*atan2(y, x - c) + d*hypot(x - c, y)/5)/tau - b*t)` |
| scope | `1 - abs(y - a*sin(tau*(x/b - c*t))*cos(pi*x/88))/d` | `1 - abs(y - a*wav(x/b - c*t)*cos(pi*x/88))/d` |

  Measured on the 26 app presets, one frame (484 LEDs) with a 24 point sine curve against the
  original: 0 LEDs differ on 17 presets, 1 or 2 LEDs differ on Plasma, Plasma lines, Lava and Scope (table error about 0.001
  right at the level). All sine layers of a preset share the one curve.
  Not reachable this way (no sine layer): Contours (noise), Bit rain (bits, noise), Membrane (cells),
  Pulse (shape, ramp), Orbit (blob). Layers of kind noise, cells, blob, shape, checks, bits, random, custom keep
  their formula in any preset. `ramp` could be reached with a saw curve, but then the curve could not start as a sine.

### Use 2: the tone curve (tried as the alternative for presets)

- On the combined signal o, before gain: `p = clamp((o/2 + 1)/2, 0, 1)`, `o' = 2 * curve_nonperiodic(p)`, then gain,
  level and mode as today. So the curve covers signals from -2 to 2 (the range of the level), not -1 to 1:
  with -1 to 1 most multi-layer presets would be clipped at once.
- Identity is `c[i] = 2*(i + 0.5)/N - 1`; it is exact for |o| <= 2*(1 - 1/N), beyond that the signal is held.
  No curve stored = no change at all (the prototype stores nothing until the first touch).
- The wrapping form `curve(fract((o + 1)/2))` is NOT in the prototype (see the lead's analysis: it rings on
  unbounded signals and has no identity).

### Additions to the settings that the modifiers needed

- PULSE, kind size: `zoom_now = zoom * (1 + depth * sin(tau * t))`, depth 0.05 to 0.8 (t after "repeats per loop").
- PULSE, kind level: `level_now = level + depth * sin(tau * t)`; the level line on the plot breathes.
- Everything else maps to what exists: MIRROR = `sym` 0 to 3; TWIST = `spin` -2 to 2; RIPPLE = a bend layer put
  first, `noise` with values 10, 5, 8, 1, op 5, amount 0.05 to 1.5; INVERT = `inv`; OUTPUT = `mode`.
- SPEED: 17 steps from -8 to 8. Size = badge speed 1 to 8, sign = `mv` +1 or -1 (reverse), 0 = stopped.
- SIZE = `zoom` on a log scale 0.3 to 3, except Rays, where it is the number of rays (zoom does nothing to rays).
- ANGLE = `rot`, except Lines, where it is the layer's own angle b (so MIRROR gives chevrons instead of a turned mirror).
- AMOUNT = `PatternRender.tuned` unchanged (7 moments x 484 LEDs, 11 halvings; band width in outline and band modes).

### Editing rules (the brush)

A gesture keeps the table as it was at touch down (`base`). In index units `f = phase * N - 0.5`.
- Every point within half a step of the finger's path takes the finger's height (linear between two touch samples)
  and is "covered". Fast strokes therefore never skip points.
- BRUSH: an uncovered point j moves by `exp(-(d/sigma)^2) * (target[e] - base[e])`, where e is the nearer end of
  the covered run, d the distance to it in points (wrapping for the wave), `sigma = 0.07 * N`. It is computed
  from `base` on every event, so nothing piles up or overshoots, however long the finger stays.
- DRAW: the same with no falloff.
- HANDLES: 8 fixed handles; the nearest is taken at touch down and moves by the finger's vertical travel
  (relative), with a raised cosine falloff of half width `1.3 * N/8`.
- SMOOTH: one pass of (1, 2, 1)/4, wrapping for the wave. Values always clamped to [-1, 1].

## What works, what does not (from simulated use)

- **Curve as carrier is the right model.** With one-layer instrument patches the picture is literally the curve swept
  over the badge, the level line is true against the curve, and the dots on the curve explain the scan.
- **Brush is the best of the three.** A single tap gives a soft dent, a fast zigzag of 4 touch samples gives a clean
  curve. DRAW leaves needle spikes when a stroke starts or ends on one point (see `shots/sheet-edit.png`, middle).
  HANDLES cannot make garbage but only makes broad humps; good as a "safe" mode, too coarse as the only one.
  A side effect of the brush: pulling one point on a steep slope leaves a small extra bump at the edge of the falloff.
- **24 points** is the better default: 16 cannot hold a pulse narrower than a sixteenth and looks soft on square
  shapes; 32 adds little on a badge 44 LEDs wide.
- **Output mode matters a lot.** In SOLID only the level crossings of the curve reach the badge: reshaping the
  curve above or below the line changes nothing, which feels dead. In DITHER the curve is the brightness and every
  stroke shows. Suggested default for instrument patches: DITHER for smooth curves, SOLID for square, pulse and steps.
  Several instrument presets start in DITHER for this reason. See `shots/sheet-modes.png`.
- **Keep level vs keep amount while drawing** (KEEP key). Keep level: cause and effect are plain (more curve above
  the line = more light), but a careless stroke can blank or flood the badge; in the test one stroke took Sonar
  from 50% to 0% lit. Keep amount: the badge never dies (same stroke: 53%, level moved from 0 to -0.9), but the line
  jumps under the finger and on square curves it jumps a lot. Suggestion: keep level as the default, because it is the
  honest one, and keep the KEEP key (or retune once on finger up instead of during the stroke; not built).
- **Presets from the app: wave vs tone.** Wave (replace the carrier) is clearly more musical: the preset keeps its
  character and gains a timbre control. But the level line is then no longer true against the curve (several layers
  add up), so the plot shows a second white trace, the combined signal along the marked row, on its own scale,
  and the level belongs to that trace. Two scales in one plot is the weakest part of the display.
  Tone works on every preset and has an identity, but any shape other than a gentle bend turns the picture into
  contour bands; it feels like a "posterise" effect, not like shaping. For presets with no sine layer the honest
  choice may be the read-only row trace with only the level draggable (today's scope); the prototype offers tone there.
- **Knobs.** Axis lock (first 5 px decide between vertical and horizontal) plus "slide away across the axis for
  fine" (full speed within 45 px, then falling to 8%) was chosen over a second finger, because two fingers are
  needed for two knobs at once (tested: works). The read-out appears top left in the plot, away from the finger.
  Stepped knobs tick (vibration where it exists, plus a very short click sound, since iPhone has no vibration).
- **Switches.** Tap toggles or steps through kinds, drag on the switch sets depth with a small bar. Cheap and
  it reads well; whether it is discoverable without a hint is open.
- **Speed.** Full update (field 88x22 + LEDs + plot at 2x) on desktop Chromium: 0.9 to 3.5 ms depending on the
  patch, about 5 ms while every frame is drawn at 375x667; lit share measurement 1 to 4 ms. No phone was measured.
  If the average passes 7 ms the field drops to every second frame.

## Weaknesses and open questions

- Not tried on a real phone; Safari's own toolbars leave about 660 to 700 px of height, the layout is built for that
  but only emulated.
- The dots on the curve are only shown for instrument patches and for tone; with several wave layers there is no
  single phase to show.
- AMOUNT does little on square and pulse curves (the share jumps between a few values). That is true to the engine.
- ANGLE does nothing visible on plain Rings and Rays; SIZE means "number of rays" on Rays. Per-shape meanings of
  the knobs may need a label that changes with the shape.
- Turning SHAPE on a preset from the app replaces its layers by one instrument layer (undo brings it back).
  Should SHAPE be disabled there instead?
- RANDOM can produce dull results (for instance nearly horizontal wide lines).
- The click sound is always on (silent switch does not mute web audio). In the app use haptics instead.
- One curve per design. Per-layer curves were not tried.
- Gain has no control in the prototype; it is kept from the preset.

## Colour (added later)

One colour setting, stepped by the COLOR key in the top row: yellow, red, green, blue, purple, white, with the
same lit values as `LEDTint.lit`. `setTint(name)` sets the one JS tint (`TINT`, used by `tc()` for the LEDs, the
plot and the rebuilt field heat tables) and five CSS variables (`--t` lit, `--tl` text, `--tp` knob pointer,
`--td` unlit lamp, `--tm` dim text) used by lamps, knob arcs, value texts and the preset display.
Text gets more white mixed in for weak colours: `white share = clamp(0.25 + (0.75 - luminance) * 0.6, 0.2, 0.5)`.
The choice is kept in localStorage (`ledlab-proto-tint`). Known flaw: with white, the white scan dots on the curve
almost vanish against the trace.

## The three modes (added later)

The top row switches PATTERN / 3D / TEXT. The design always holds all three (`S` pattern, `O` 3D settings, `X` text
settings, as `Design` in the app); switching keeps each one's state. Undo and redo store all three plus the mode, so
they also step back across a mode switch. The knobs and switches stay in place; their meaning (and the knob labels)
change with the mode. Controls with no meaning are shown greyed out, not hidden.

| Control | PATTERN | 3D | TEXT |
|---|---|---|---|
| Knob 1 | SHAPE: 9 instrument shapes | SHAPE: the 22 shapes | FONT: the 18 fonts |
| Knob 2 | SIZE: zoom (rays: count) | SIZE: `o.size` 1 to 8 | LAYOUT: tiny fonts 2 lines / 1 line / wide / tall / tall wide; other fonts 1 line / wide |
| Knob 3 | AMOUNT: lit share | COPIES: `o.num` 1 to 5 | SPACING: `x.gap` 0 to 4 |
| Knob 4 | SPEED -8..8 (reverse = `mv` -1) | SPEED -8..8 (reverse plays the loop backwards; prototype only, the app has no such setting) | SPEED 0..8 |
| Knob 5 | ANGLE: `rot` (lines: own angle) | ROLL: `o.rz` | disabled |
| MIRROR | `sym` | `o.mir` | disabled |
| TWIST | `spin` | `o.sz` -3..3 (rolls per loop) | disabled |
| RIPPLE | noise bend layer | `o.wob` 0..45 | disabled |
| PULSE | size or level | `o.pulse` 0..0.8 | disabled |
| INVERT | `inv` | `o.inv` | `x.inv` |
| OUTPUT | solid / outline / bands / dither | outline / dotted / shown / solid (`o.back` 0,1,2 and `o.fill` 1); "lines only" where the shape has no faces | disabled |
| Key row 1 | 7 wave shapes | motions: spin, swing, tumble, wobble, breathe, side | the 7 movements |
| Key row 2 | touch, points, smooth, reset, keep, wave/tone | motions: roll, float, fly, orbit, still; BACKDROP; SIZE FIT; ANGLE RESET | WAVE PATH (sine / curve); TEXT SAMPLE; TEXT CLEAR |
| Display | field + curve plot | turn pad | text tape |

### 3D

- The engine is the JavaScript of the web app, copied unchanged: the 22 shapes, the 11 motions, `pose`, `project`,
  `raster3`, `fit3`, the 23 presets. It was not compared line by line with the Swift files; the settings have the
  same fields as `SolidSettings`.
- Turn pad: the projected shape as a glowing vector drawing at continuous time, the LED centres as faint dots, the
  badge edge as a dashed frame. Dragging turns it as `Editing.turn` does (0.8 degrees per point, tilt clamped to
  +-90); on release the size is fitted again if it was fitted before (as in the app; `fit3` takes 15 to 35 ms on a
  desktop). With one copy that stays in place the pad zooms in (up to 2.4x) so the shape is large.
- BACKDROP puts the current pattern behind the shape (`o.bg = "mine"`), thinned to 14% lit as in the app; the pad shows
  that pattern's field dimly inside the frame. The two presets with a named backdrop work too.
- A motion key sets the motion values, the copies it wants (fly 4, orbit 2, else 1) and fits the size.
  TWIST, RIPPLE and PULSE change single motion values, after which no motion key is lit.
- Missing compared with the app: stretch (`wide`), perspective, stagger of copies (`off`), nodding and swinging
  amounts, frames per loop, still image and moment, choosing any preset as backdrop, backdrop amount.

### TEXT

- Ported from Swift to JavaScript: `TextRender` (line setting, placing, two lines, double height, double width, pages,
  all seven movements), the glyph lookup of `PixelFont` (replacements, accents falling back to the plain letter),
  `PixelSymbols`, and all 18 fonts of `FontData` unchanged. Not checked against the Swift output frame by frame
  (Swift was not run here), only by eye. Grapheme clusters are approximated by code points.
- Typing: a real text field styled as a display line, directly under the badge, so that badge and field stay above
  the phone keyboard. Return closes the keyboard. TEXT SAMPLE steps through a few texts without the keyboard.
  Only one line can be typed (the app allows a line break for the two line layout).
- Text tape: scroll shows the whole strip (with 44 dark columns before and after) wrapped into rows of 88 columns;
  the other movements show their frames side by side, two per row. The frame around 44 columns is what the badge
  shows now; it moves as the text plays. Dragging on the tape scrubs (playback waits while the finger is down).
  Warnings of the plan (missing glyphs, too wide, rows cut off, end left out) appear in the caption.
- WAVE PATH (tried idea): in the wave movement the letters can ride on the pattern mode's curve instead of a sine:
  `shift(column i, frame n) = middle + round(swing * wav(i/22 - n/20))`. The path is drawn under the tape, read only;
  it is edited in pattern mode. Verdict: it works and costs nothing in the engine, but the effect is small, because
  `swing` is only the free rows above and below the letters (1 row for an 8 row font, 3 for the tiny ones). It
  would need the curve editor inside text mode to be worth having; as built it is a curiosity.
- Missing compared with the app: the text's own name, line breaks, the notes for scroll (the badge scrolls it itself).

## Preset browser (added later)

Tapping the name display slides a panel up over the instrument: a grid of tiles, three per row, each a 44x11
thumbnail that plays (20 frames per preset, made once and kept; a few per frame so the panel opens at once; only
tiles in view are redrawn, about 7 times a second), with the name below. First a RANDOM tile, then sections:
PATTERN mode INSTRUMENT (11) and PATTERNS (all 26 app presets); 3D mode PRESETS (23) and SHAPES (22); TEXT mode
STYLES (16, shown with their sample text; choosing one keeps the user's text) and FONTS (18). The current preset has
a lit border and is scrolled into view. The grid scrolls natively (`touch-action: pan-y` on the grid only). A wide
CLOSE key stays at the bottom. Previous and next keys on the strip still step through the presets of the mode.

Open points: the tiles are 4:1 and small (three per row at 375 wide gives 100 px thumbnails); two per row would read
better but doubles the scrolling. Kept designs of the user ("My designs" in the app) are not in the prototype.

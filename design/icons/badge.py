#!/usr/bin/env python3
"""LED Lab app icon where the icon itself is the badge: no ground, the case fills the icon to its edges.
The real badge is 44 x 11 LEDs. Here it is squared up to 11 x 11, and the system's icon corners are the case's corners.
Case, plexiglass, LEDs, light and grade are those of studio_and_fabric.py, which draws it with full=11.
Rebuild: python3 badge.py            -> badge.png (yellow), badge-red.png, -green, -blue, -purple, -white
         python3 badge.py red        -> only badge-red.png
         python3 badge.py yellow res=400 spp=24    (key=value pairs go on to studio_and_fabric.py)
Install: scripts/install_icons.py Badge=design/icons/badge
Needs Python 3.13 and: pip install bpy pillow numpy."""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
COLOURS = ['yellow', 'red', 'green', 'blue', 'purple', 'white']
LEDS = 11      # each way: the rows of the real badge
colours = [a for a in sys.argv[1:] if '=' not in a] or COLOURS
for colour in colours:
    out = 'badge.png' if colour == 'yellow' else 'badge-%s.png' % colour
    subprocess.run([sys.executable, os.path.join(HERE, 'studio_and_fabric.py'), 'full=%d' % LEDS, 'led=' + colour, 'out=' + out]
                   + [a for a in sys.argv[1:] if '=' in a], check=True)

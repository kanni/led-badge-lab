"""The signal chain shown on the panel: CURVE (one period) -> FIELD (88 x 22) -> LEDS (44 x 11). Pure numpy, no randomness."""
import numpy as np
LEVEL = .50
def curve(t):
    """one period of the hand-shaped waveform, 0..1"""
    t = np.asarray(t, float) % 1.0
    def bump(c, w, h):
        d = (t - c + .5) % 1.0 - .5; return h * np.exp(-(d / w) ** 2)
    v = bump(.30, .115, .87) + bump(.52, .07, .27) + bump(.73, .095, .66) + .08
    return np.clip(v, 0, 1)
def phase(nx=88, ny=22):
    """SHAPE = SPIRAL, warped by plasma (AMOUNT), TWIST on"""
    y, x = np.mgrid[0:ny, 0:nx]; u = (x + .5) / nx * 8 - 4; v = (y + .5) / ny * 2 - 1
    cx, cy = -.55, .12; dx, dy = u - cx, (v - cy) * 1.0; r = np.hypot(dx, dy); a = np.arctan2(dy, dx)
    warp = .16 * np.sin(1.7 * u + 1.1) * np.cos(2.3 * v - .4) + .10 * np.sin(2.9 * v + .8 * u)
    return a / (2 * np.pi) * 2 + .46 * r ** .85 + warp + .12
def field(): return curve(phase())
def leds():
    f = field(); return f.reshape(11, 2, 44, 2).mean((1, 3))
if __name__ == '__main__':
    from PIL import Image
    f = field(); l = leds(); l = np.where(l > LEVEL, l, 0)
    a = np.kron(f, np.ones((8, 8))); b = np.kron(l, np.ones((16, 16)))
    Image.fromarray((np.vstack([a, b]) * 255).astype(np.uint8)).save('pattern-preview.png')
    print((l > 0).mean())

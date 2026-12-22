"""Makes the addon's icon (addon/ForeverTiers/icon.tga) from the site logo (assets/img/src/logo-mark.png) without its
black background: each pixel's alpha comes from its brightness, so the cyan glow fades out softly instead of a hard cut,
and the colour is un-premultiplied so the edges do not darken. Run again only when the logo changes.

    python tools/addon/make_icon.py
"""
import os

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
KNEE = 70  # brightness from which a pixel is fully opaque


def main():
    im = Image.open(os.path.join(ROOT, 'assets/img/src/logo-mark.png')).convert('RGB')
    out = Image.new('RGBA', im.size)
    src, dst = im.load(), out.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b = src[x, y]
            m = max(r, g, b)
            a = min(255, m * 255 // KNEE)
            if a < 8:
                dst[x, y] = (0, 0, 0, 0)
                continue
            k = 255 / a  # un-premultiply against black
            dst[x, y] = (min(255, int(r * k)), min(255, int(g * k)), min(255, int(b * k)), a)
    box = out.getbbox()
    out = out.crop(box)
    side = max(out.size)
    sq = Image.new('RGBA', (side, side))
    sq.paste(out, ((side - out.size[0]) // 2, (side - out.size[1]) // 2))
    icon = sq.resize((64, 64), Image.LANCZOS)
    path = os.path.join(ROOT, 'addon/ForeverTiers/icon.tga')
    icon.save(path)  # uncompressed 32-bit TGA, a size WoW loads (power of two)
    icon.resize((256, 256), Image.NEAREST).save(os.path.join(os.environ.get('TEMP', '.'), 'ft_icon_preview.png'))
    print('wrote', path, icon.size, 'from', box)


if __name__ == '__main__':
    main()

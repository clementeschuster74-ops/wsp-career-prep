import sys, glob, os
from PIL import Image, ImageDraw
src, out, w = sys.argv[1], sys.argv[2], int(sys.argv[3])
files = sorted(f for f in glob.glob(src + '/*.png') if not f.endswith('.full.png'))
ims = []
for f in files:
    im = Image.open(f).convert('RGB'); h = int(im.height * w / im.width)
    ims.append((os.path.basename(f)[:-4], im.resize((w, h))))
cols = 6; rows = (len(ims) + cols - 1) // cols; ch = max(i.height for _, i in ims) + 18
sheet = Image.new('RGB', (cols * (w + 8), rows * ch), 'white'); d = ImageDraw.Draw(sheet)
for k, (n, im) in enumerate(ims):
    x, y = (k % cols) * (w + 8), (k // cols) * ch
    d.text((x + 2, y + 2), n, fill='red'); sheet.paste(im, (x, y + 16))
sheet.save(out)

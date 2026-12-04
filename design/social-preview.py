# Draws docs/images/social-preview.png (1280x640), the card GitHub shows when the repo is shared.
# Run from the repo root: python3 design/social-preview.py
from PIL import Image, ImageDraw, ImageFont

W, H = 1280, 640
img = Image.new("RGB", (W, H))
top, bottom = (24, 20, 46), (10, 10, 18)
for y in range(H):
    t = y / H
    ImageDraw.Draw(img).line([(0, y), (W, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))

icon = Image.open("design/icon-1024.png").convert("RGBA").resize((300, 300), Image.LANCZOS)
img.paste(icon, (100, 110), icon)

def font(size, weight):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    f.set_variation_by_axes([100, min(96, max(17, size)), 400, weight])  # width, optical size, grade, weight
    return f

d = ImageDraw.Draw(img)
d.text((450, 150), "Ramble", font=font(104, 700), fill=(255, 255, 255))
d.text((454, 285), "Private dictation for your Mac", font=font(40, 500), fill=(214, 206, 255))
d.text((454, 345), "Hold a key, talk, and clean text appears in any app.", font=font(28, 400), fill=(170, 168, 190))
d.text((454, 385), "Open-weight models, all on your Mac. Free and open source.", font=font(28, 400), fill=(170, 168, 190))

pill = Image.open("docs/images/pill-listening.png").convert("RGBA")
pill = pill.resize((int(pill.width * 0.75), int(pill.height * 0.75)), Image.LANCZOS)
img.paste(pill, (430, 445), pill)
img.save("docs/images/social-preview.png")
print("saved docs/images/social-preview.png")

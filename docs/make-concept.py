from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
import os

S = 2
W, H = 1600, 1000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "island-concept.png")

AVENIR = "/System/Library/Fonts/Avenir Next.ttc"
FACES = {"bold": 0, "demi": 2, "medium": 5, "regular": 7}
_fonts = {}

def F(size, face="regular"):
    key = (size, face)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(AVENIR, size * S, index=FACES[face])
    return _fonts[key]

def B(*vals):
    return tuple(int(v * S) for v in vals)

# ---- background: vertical gradient + soft glow ----
grad = Image.new("RGB", (1, H * S))
top = (18, 25, 36); bot = (7, 10, 15)
for y in range(H * S):
    t = y / (H * S - 1)
    grad.putpixel((0, y), tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
img = grad.resize((W * S, H * S))

glow = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse(B(100, -300, 950, 420), fill=(54, 159, 137, 35))
gd.ellipse(B(950, -350, 1750, 300), fill=(70, 97, 180, 28))
glow = glow.filter(ImageFilter.GaussianBlur(130 * S))
img = Image.alpha_composite(img.convert("RGBA"), glow).convert("RGB")
d = ImageDraw.Draw(img)

MINT = "#7be2c1"
WHITE = "#eef4fa"
GRAY = "#93a1b5"
DIM = "#5d6a7d"

# ---- header ----
d.text(B(90, 62), "LIVEDOC   ·   CONCEPT FRAME", font=F(21, "demi"), fill=MINT)
d.text(B(88, 94), "The page that lives in your notch.", font=F(64, "bold"), fill=WHITE)
d.text(B(91, 186), "A Markdown checklist with a focus timer — always one hover away, never in your way.",
       font=F(25, "regular"), fill=GRAY)

# top-right tag
tag = "SWIFTUI + APPKIT  ·  macOS 15.6+"
tw = d.textlength(tag, font=F(17, "demi")) / S
d.rounded_rectangle(B(1510 - tw - 32, 72, 1510, 106), radius=17 * S,
                    fill="#121f22", outline="#2a4b45", width=1 * S)
d.text(B(1510 - tw - 16, 78), tag, font=F(17, "demi"), fill=MINT)

# ---- panels ----
PX1, PX2, PW, PY, PH = 90, 830, 680, 298, 585

def new_layer():
    return Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))

def comp(layer, x, y, w, h, r=26):
    mask = Image.new("L", (W * S, H * S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(B(x, y, x + w, y + h), radius=r * S, fill=255)
    alpha = ImageChops.multiply(layer.getchannel("A"), mask)
    img.paste(layer.convert("RGB"), (0, 0), alpha)

def panel_shell(x, menu_items=None):
    layer = new_layer()
    ld = ImageDraw.Draw(layer)
    ld.rectangle(B(x, PY, x + PW, PY + PH), fill="#101620")
    comp(layer, x, PY, PW, PH)
    # border
    d.rounded_rectangle(B(x, PY, x + PW, PY + PH), radius=26 * S, outline="#2b3546", width=1 * S)
    # menu bar band
    layer = new_layer(); ld = ImageDraw.Draw(layer)
    ld.rectangle(B(x, PY, x + PW, PY + 36), fill="#1b2734")
    ld.line(B(x, PY + 36, x + PW, PY + 36), fill="#2d3b4c", width=1 * S)
    comp(layer, x, PY, PW, 36, r=26)
    # redo top corners only: use rectangle strip
    ld2 = ImageDraw.Draw(img)
    # fake menu text
    items = menu_items if menu_items else ["Finder", "File", "Edit", "View", "Window", "Help"]
    tx = x + 24
    for i, it in enumerate(items):
        ld2.text(B(tx, PY + 9), it, font=F(14, "medium" if i == 0 else "regular"),
                 fill="#cdd7e5" if i == 0 else "#aebccd")
        tx += ld2.textlength(it, font=F(14, "medium" if i == 0 else "regular")) / S + (21 if i else 26)
    right = "09:41  Wed 16"
    rw = ld2.textlength(right, font=F(14, "medium")) / S
    ld2.text(B(x + PW - 24 - rw, PY + 9), right, font=F(14, "medium"), fill="#cdd7e5")

def notch(x, y=PY, w=220, h=38, radius=15):
    # black hardware notch clipped to the top edge
    d.rounded_rectangle(B(x, y - 20, x + w, y + h), radius=radius * S, fill="#000000",
                        corners=(False, False, True, True))
    # camera lens
    d.ellipse(B(x + w/2 - 5, y + h/2 - 5, x + w/2 + 5, y + h/2 + 5), fill="#0e131b")

def caption(x, num, title, body):
    d.text(B(x + 34, PY + PH - 96), num + "   ·   " + title, font=F(19, "demi"), fill=MINT)
    d.text(B(x + 34, PY + PH - 64), body, font=F(21, "regular"), fill="#b4c0d0")

# ---------- panel 1: compact ----------
x = PX1
panel_shell(x, ["Finder", "File"])
# soft desktop light behind the notch
layer = new_layer(); ld = ImageDraw.Draw(layer)
ld.ellipse(B(x + 80, PY - 30, x + 430, PY + 170), fill=(38, 92, 101, 90))
ld.ellipse(B(x + 300, PY - 40, x + 690, PY + 140), fill=(36, 54, 92, 80))
layer = layer.filter(ImageFilter.GaussianBlur(24 * S))
comp(layer, x, PY + 36, PW, 200, r=4)
# island compact items
cx = x + PW / 2
notch(cx - 110, PY)
# leading: ring + 3/7
lead = "3/7"
lw = d.textlength(lead, font=F(29, "bold")) / S
d.arc(B(cx - 110 - 34 - lw - 26, PY + 8, cx - 110 - 34 - lw, PY + 30), 0, 290, fill=MINT, width=2 * S)
d.text(B(cx - 110 - 14 - lw, PY + 5), lead, font=F(29, "bold"), fill=WHITE)
# trailing: 24:32
trail = "24:32"
d.text(B(cx + 110 + 20, PY + 5), trail, font=F(29, "bold"), fill=MINT)
# caption
caption(x, "01", "COMPACT", "3 of 7 done · 24:32 left — shown only while a timer runs.")

# hover hint: pointer + dashed line
hx, hy = cx + 138, PY + 90
for i in range(4):
    d.line(B(hx - 40 - i * 12, hy - 12, hx - 50 - i * 12, hy - 22), fill="#53637a", width=2 * S)
d.polygon(B(hx, hy, hx, hy + 27, hx + 8, hy + 21, hx + 15, hy + 35, hx + 20, hy + 32,
            hx + 13, hy + 19, hx + 23, hy + 18), fill="#dbe6f2", outline="#0c0f14")
d.text(B(hx + 30, hy - 2), "hover", font=F(17, "medium"), fill="#8292a6")

# ---- the document, shown in panel 1's free space ----
MENLO = "/System/Library/Fonts/Menlo.ttc"
def M(size):
    return ImageFont.truetype(MENLO, size * S)

d.text(B(x + 34, 440), "THE DOCUMENT  ·  Today.md", font=F(16, "demi"), fill="#6f8196")
d.rounded_rectangle(B(x + 34, 468, x + PW - 34, 636), radius=18 * S, fill="#0c121b",
                    outline="#243246", width=1 * S)
lines = [
    ("# Wednesday", "#7b8a9d", 0),
    ("- [ ]  Ship the livedoc plan  !now", "#eef4fa", 1),
    ("- [ ]  Reply to Sam", "#d7e1ec", 0),
    ("- [x]  Standup notes", "#5f6f82", 0),
]
ly = 482
for text, color, bold in lines:
    f = ImageFont.truetype(MENLO, 19 * S)
    dd = ImageDraw.Draw(img)
    dd.text(B(x + 56, ly), text, font=f, fill=color)
    ly += 31
d.text(B(x + PW - 166, 604), "plain Markdown", font=F(15, "medium"), fill="#5b6c80")


# ---------- panel 2: expanded ----------
x = PX2
panel_shell(x)
cx = x + PW / 2
# expanded black body
d.rounded_rectangle(B(x + 20, PY + 24, x + PW - 20, PY + 462), radius=34 * S, fill="#000000")
d.rounded_rectangle(B(cx - 110, PY - 20, cx + 110, PY + 60), radius=15 * S, fill="#000000",
                    corners=(False, False, True, True))
d.ellipse(B(cx - 5, PY + 14, cx + 5, PY + 24), fill="#111820")

X0 = x + 48
XR = x + PW - 48
# title row
d.text(B(X0, PY + 62), "Today", font=F(41, "bold"), fill=WHITE)
t = "3 of 7"
tw = d.textlength(t, font=F(19, "demi")) / S
d.text(B(XR - tw, PY + 79), t, font=F(19, "demi"), fill=MINT)
# progress bar
d.rounded_rectangle(B(X0, PY + 122, XR, PY + 126), radius=2 * S, fill="#242d3c")
d.rounded_rectangle(B(X0, PY + 122, X0 + (XR - X0) * 3 / 7, PY + 126), radius=2 * S, fill=MINT)

tasks = [("Ship the livedoc plan", False, "now"), ("Reply to Sam", False, None), ("Standup notes", True, None)]
ty = PY + 146
for i, (text, checked, pill) in enumerate(tasks):
    bx = X0 + 2
    if checked:
        d.rounded_rectangle(B(bx, ty, bx + 27, ty + 27), radius=8 * S, fill=MINT)
        d.line(B(bx + 6, ty + 14, bx + 12, ty + 20), fill="#06251e", width=3 * S)
        d.line(B(bx + 12, ty + 20, bx + 22, ty + 8), fill="#06251e", width=3 * S)
    else:
        d.rounded_rectangle(B(bx, ty, bx + 27, ty + 27), radius=8 * S,
                            outline="#50627a" if i else "#7be2c1", width=2 * S)
    d.text(B(X0 + 44, ty - 4), text, font=F(24, "medium"),
           fill="#6d7b8d" if checked else WHITE)
    if pill:
        tw = d.textlength(text, font=F(24, "medium")) / S
        px = X0 + 44 + tw + 16
        d.rounded_rectangle(B(px, ty + 1, px + 46, ty + 27), radius=13 * S, fill="#2a2113",
                            outline="#6a4d22", width=1 * S)
        d.text(B(px + 11, ty + 3), pill, font=F(16, "demi"), fill="#f0b563")
    ty += 52

# input box
iy = PY + 332
d.rounded_rectangle(B(X0, iy, XR, iy + 62), radius=16 * S, fill="#131a25",
                    outline="#33445a", width=1 * S)
d.text(B(X0 + 20, iy + 16), "+  Add a line...", font=F(23, "medium"), fill="#77879b")
hint = "Cmd+Return"
hw = d.textlength(hint, font=F(14, "medium")) / S
d.rounded_rectangle(B(XR - hw - 22, iy + 17, XR - 10, iy + 43), radius=8 * S, fill="#1d2735")
d.text(B(XR - hw - 16, iy + 19), hint, font=F(14, "medium"), fill="#8c9db2")

# bottom row: focus pill + open file
by = PY + 414
d.rounded_rectangle(B(X0, by, X0 + 186, by + 40), radius=20 * S, fill="#11241f",
                    outline="#2a5a4c", width=1 * S)
d.ellipse(B(X0 + 17, by + 11, X0 + 35, by + 29), outline=MINT, width=2 * S)
d.line(B(X0 + 33, by + 11, X0 + 33, by + 20), fill=MINT, width=2 * S)
d.text(B(X0 + 46, by + 7), "Start 25:00 focus", font=F(19, "demi"), fill=MINT)
ow = d.textlength("Open file", font=F(18, "medium")) / S
d.text(B(XR - ow, by + 9), "Open file", font=F(18, "medium"), fill="#8fa1b6")

caption(x, "02", "EXPANDED", "Hover or click. Tick, add or time — then it folds away.")

# ---------- footer ----------
d.text(B(90, 925), "Not a dashboard. One plain Markdown file — editable in the island and in any editor.",
       font=F(20, "medium"), fill="#8290a2")
d.text(B(90, 955), "Measured on this Mac: notch 220 × 38 pt  ·  screen 1800 × 1169 pt @ 2×  ·  macOS 27.3",
       font=F(16, "regular"), fill=DIM)

img = img.resize((W, H), Image.LANCZOS)
img.save(OUT)

print("saved", OUT, img.size)

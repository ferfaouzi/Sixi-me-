#!/usr/bin/env python3
"""Génère les PNG du projet : logo, icônes Android et illustrations.

Les illustrations viennent de Fluent Emoji Flat (Microsoft, licence MIT), paquet npm
@iconify-json/fluent-emoji-flat. Usage :
  npm pack @iconify-json/fluent-emoji-flat && tar xzf iconify-json-fluent-emoji-flat-*.tgz
  python3 tool/build_art.py package/icons.json <chrome>
Seules les illustrations citées dans assets/topics et lib sont produites.
"""
import json, pathlib, re, subprocess, sys, tempfile
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
data = json.load(open(sys.argv[1]))
chrome = sys.argv[2]
icons = data["icons"]
names = set()
for f in (root / "assets/topics").glob("*.txt"):
    for line in f.read_text().splitlines():
        if line.startswith("## "):
            names |= {x.strip() for x in line.split("|")[3].split(",")}
code = "".join(p.read_text() for p in (root / "lib").rglob("*.dart"))
names |= {m for m in re.findall(r"'([a-z0-9]+(?:-[a-z0-9]+)*)'", code) if m in icons and len(m) > 2}
missing = sorted(n for n in names if n not in icons)
if missing:
    sys.exit(f"Illustrations inconnues : {missing}")

def shot(html, w, h, out):
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False) as t:
        t.write(html)
    subprocess.run([chrome, "--headless=new", "--no-sandbox", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", f"--window-size={w},{h}", f"--screenshot={out}", f"file://{t.name}"],
                   check=True, capture_output=True)

tmp = pathlib.Path(tempfile.mkdtemp())
S, COLS = 192, 10
out = root / "assets/images/art"
out.mkdir(parents=True, exist_ok=True)
for old in out.glob("*.png"):
    if old.stem not in names:
        old.unlink()
names = sorted(names)
for k in range(0, len(names), 100):
    part = names[k:k + 100]
    cells = "".join(
        f'<svg style="position:absolute;left:{i % COLS * S}px;top:{i // COLS * S}px" width="{S}" height="{S}" '
        f'viewBox="0 0 {icons[n].get("width", data.get("width", 32))} {icons[n].get("height", data.get("height", 32))}">{icons[n]["body"]}</svg>'
        for i, n in enumerate(part))
    # Chrome réserve de la hauteur : on capture un peu plus grand.
    shot(f'<body style="margin:0">{cells}</body>', COLS * S, 10 * S + 200, tmp / "sheet.png")
    im = Image.open(tmp / "sheet.png").convert("RGBA")
    for i, n in enumerate(part):
        x, y = i % COLS * S, i // COLS * S
        im.crop((x, y, x + S, y + S)).quantize(128, method=Image.Quantize.FASTOCTREE).save(out / f"{n}.png", optimize=True)

svg = (root / "tool/art/logo.svg").read_text()
def logo(markup, size, path):
    shot(f'<body style="margin:0"><div style="width:{size}px;height:{size}px">{markup}</div></body>', size, size + 200, tmp / "l.png")
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.open(tmp / "l.png").convert("RGBA").crop((0, 0, size, size)).save(path, optimize=True)

res = root / "android/app/src/main/res"
logo(svg, 384, root / "assets/images/logo.png")
fg = re.sub(r'<rect id="bg"[^>]*/>', "", svg).replace('viewBox="0 0 512 512"', 'viewBox="-140 -122 792 792"')
for d, s in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    logo(svg, s, res / f"mipmap-{d}/ic_launcher.png")
    logo(fg, s * 108 // 48, res / f"mipmap-{d}/ic_launcher_foreground.png")
logo(svg, 288, res / "drawable-xhdpi/splash_logo.png")
banner = f'''<body style="margin:0"><style>@font-face{{font-family:L;src:url(file://{root}/assets/fonts/Lalezar-Regular.ttf)}}</style>
<div style="width:320px;height:180px;background:linear-gradient(135deg,#12A574,#1698A5);display:flex;align-items:center;direction:rtl;font-family:L;color:#fff;font-size:42px;line-height:1.1;padding:0 14px;box-sizing:border-box;gap:10px">
<div style="width:120px;flex:none">{svg}</div><div>أنا المنشّط الصغير</div></div></body>'''
shot(banner, 500, 380, tmp / "b.png")
(res / "drawable-xhdpi").mkdir(exist_ok=True)
Image.open(tmp / "b.png").convert("RGB").crop((0, 0, 320, 180)).save(res / "drawable-xhdpi/tv_banner.png")
print(len(names), "illustrations")

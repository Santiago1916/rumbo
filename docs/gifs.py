"""Genera los GIF del README con el código real del reloj.

    make gifs      (necesita Google Chrome y Pillow)

Chrome dibuja todos los cuadros en una sola página, con la misma lógica y el mismo canvas que usa el reloj.
"""
import json
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
WIDTH, HEIGHT, COLUMNS, OUTPUT = 520, 610, 8, 300

PAGE = """<!doctype html><meta charset="utf-8"><style>
body{margin:0;background:#fff;font-family:-apple-system,sans-serif;width:%(page)dpx;display:flex;flex-wrap:wrap}
.cell{position:relative;width:520px;height:610px;overflow:hidden}
.watch{position:absolute;left:33px;top:33px;width:454px;height:454px;border-radius:50%%;overflow:hidden;background:#000;box-shadow:0 0 0 16px #3a3d45,0 0 0 20px #22242a}
.watch canvas{width:454px;height:454px}
.watch div{position:absolute;text-align:center;white-space:nowrap;overflow:hidden}
.dist{left:167px;width:200px;top:34px;font-size:44px}.street{left:62px;width:330px;top:90px;font-size:26px;color:#fff}
.trip{left:97px;width:260px;top:390px;font-size:24px;color:#b4b4bc}
.note{position:absolute;top:528px;width:520px;text-align:center;font-size:31px;font-weight:600;color:#24292f}
.buzz .watch{box-shadow:0 0 0 16px #ffc700,0 0 0 20px #22242a}
</style><body><script>
const items=%(items)s;
let buzzed=0;
const def=(function(P2pClient,vibrator,brightness,setTimeout,clearTimeout){%(body)s})(null,{vibrate(){buzzed++}},{setKeepScreenOn(){}},(f,ms)=>{if(ms<5000)f()},()=>{});
const {data,...methods}=def;
const app=Object.assign({count:0,frames:0,theme:null,colors:'',sequence:-1,maneuver:-1,alerted:0},data,methods);
let hold=0;
for(const item of items){
  const cell=document.createElement('div');cell.className='cell';
  cell.innerHTML='<div class="watch"><canvas width="466" height="466"></canvas><div class="dist"></div><div class="street"></div><div class="trip"></div></div><div class="note"></div>';
  document.body.append(cell);
  const c=cell.querySelector('canvas');app.$refs={a:c,b:c};
  buzzed=0;if(item.count)app.count=item.count;
  app.receive(item.message);
  if(item.canvas){app.draw(JSON.parse(item.canvas))}
  hold=buzzed?3:hold-1;
  if(hold>0)cell.classList.add('buzz');
  for(const k of ['dist','street','trip'])cell.querySelector('.'+k).textContent=app[k];
  cell.querySelector('.dist').style.color=app.color;cell.querySelector('.street').style.color=app.ink;cell.querySelector('.trip').style.color=app.soft;
  cell.querySelector('.note').textContent=item.note||(hold>0?'El reloj vibra':'');
}
</script>"""


def body():
    source = open(os.path.join(ROOT, "watch/entry/src/main/js/MainAbility/pages/index/index.js")).read()
    return re.sub(r"^import .*$", "", source, flags=re.M).replace("export default", "return")


def ride(path, first, last):
    with open(path) as f:
        return [{"message": line} for line in f.read().split("\n")[first:last]]


# Ruta, calles y fondo. Los dos primeros son los predeterminados de MapColors.swift.
DAY, NIGHT, CUSTOM = "0b63d8b4b9c2f4f4f0", "2f8cff4a4f5a000000", "ff4fa35b4a8a1a1033"


def paint(items, colors):
    """Los mismos cuadros con otros colores."""
    result = []
    for item in items:
        message = json.loads(item["message"])
        if message["k"] == "f":
            message["l"], message["c"] = int(colors == DAY), colors
        result.append({**item, "message": json.dumps(message)})
    return result


def render(items, name, milliseconds):
    rows = -(-len(items) // COLUMNS)
    with tempfile.TemporaryDirectory() as folder:
        page, shot = os.path.join(folder, "page.html"), os.path.join(folder, "shot.png")
        with open(page, "w") as f:
            f.write(PAGE % {"page": WIDTH * COLUMNS, "items": json.dumps(items), "body": body()})
        subprocess.run(
            [CHROME, "--headless", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={folder}/profile",
             f"--window-size={WIDTH * COLUMNS},{HEIGHT * rows}", f"--screenshot={shot}", f"file://{page}"],
            check=True, capture_output=True, timeout=60,
        )
        sheet = Image.open(shot).convert("RGB")
    if sheet.getpixel((WIDTH // 2, HEIGHT // 2)) == (255, 255, 255):
        raise SystemExit(f"{name}: Chrome no dibujó el reloj")
    size = (OUTPUT, OUTPUT * HEIGHT // WIDTH)
    cells = []
    for i in range(len(items)):
        x, y = i % COLUMNS * WIDTH, i // COLUMNS * HEIGHT
        cells.append(sheet.crop((x, y, x + WIDTH, y + HEIGHT)).resize(size, Image.LANCZOS))
    # Una sola paleta evita parpadeos y reduce el tamaño.
    strip = Image.new("RGB", (size[0], size[1] * (len(cells) + 10)))
    for i, cell in enumerate(cells):
        strip.paste(cell, (0, size[1] * i))
    # Sin esto, los colores que ocupan poca área se pierden.
    for i, color in enumerate(["#ff6a3d", "#ffc700", "#2f8cff", "#4a4f5a", "#a34f00", "#c81e1e", "#0b63d8", "#b4b9c2", "#ff4fa3", "#5b4a8a"]):
        strip.paste(color, (0, size[1] * (len(cells) + i), size[0], size[1] * (len(cells) + i + 1)))
    palette = strip.quantize(96)
    cells = [cell.quantize(palette=palette, dither=Image.Dither.NONE) for cell in cells]
    path = os.path.join(ROOT, "docs/media", name)
    cells[0].save(path, save_all=True, append_images=cells[1:], loop=0,
                  duration=[milliseconds] * (len(cells) - 1) + [2000], optimize=True)
    print(f"{name}: {len(cells)} cuadros, {os.path.getsize(path) // 1024} KB")


def main(trip, detour):
    os.makedirs(os.path.join(ROOT, "docs/media"), exist_ok=True)

    turn = ride(trip, 122, 152)
    render(paint(turn, DAY), "giro-dia.gif", 350)
    render(paint(turn, NIGHT), "giro-noche.gif", 350)
    render(paint(turn, CUSTOM), "giro-colores.gif", 350)

    everything = ride(detour, 0, None)
    chained = next(i for i, item in enumerate(everything) if json.loads(item["message"])["t"] and json.loads(item["message"])["m"] < 260)
    render(paint(everything[chained : chained + 22], NIGHT), "giros-seguidos.gif", 450)

    items = ride(detour, 0, 48)
    maneuvers = [json.loads(item["message"])["i"] for item in items]
    # Al recalcular, las maniobras siguen numerándose después de las de la ruta anterior.
    change = next(i for i in range(1, len(items)) if maneuvers[i] - maneuvers[i - 1] > 1)
    missed = maneuvers.index(maneuvers[change - 1])
    items = items[: change + 14]
    for i in range(missed, change):
        items[i]["note"] = "Te pasas el giro"
    for i in range(change, change + 6):
        items[i]["note"] = "Ruta recalculada"
    render(paint(items, DAY), "desvio.gif", 450)

    items = ride(trip, -14, None)
    count = len(ride(trip, 0, None))
    items.append({"message": json.dumps({"k": "x", "a": 1, "n": count}), "canvas": items[-1]["message"], "count": count})
    render(items, "llegada.gif", 450)


if __name__ == "__main__":
    main(*sys.argv[1:])

// Ejecuta la lógica real de la página con los mensajes de un viaje y genera una vista previa.
//   node watch/tools/check.mjs viaje.jsonl docs/preview.html
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'

const main = new URL('../entry/src/main/', import.meta.url)
const read = (path) => readFileSync(new URL(path, main))
const script = (path) => read(`js/MainAbility/${path}`).toString().replace(/^import .*$/gm, '')
const source = script('pages/index/index.js')

// Lo que rechaza el instalador del reloj: regex con error 34 e íconos de otro tamaño con error 40.
for (const file of readdirSync(new URL('js/', main), { recursive: true }).filter((f) => f.endsWith('.js'))) {
  const code = read(`js/${file}`).toString().replace(/\/\*[\s\S]*?\*\//g, '').replace(/'(\\.|[^'\\\n])*'/g, "''")
  assert(!/(^|[=(,:\s])\/(?![/*\s])[^/\n]+\/[gimuy]*[.,;)\s]|RegExp/m.test(code), `${file}: el motor del reloj no admite regex`)
}
for (const [icon, size] of [['icon.png', 104], ['icon_small.png', 92]]) {
  const png = read(`resources/base/media/${icon}`)
  assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20)], [size, size], `${icon} debe medir ${size} x ${size}`)
}

// El motor rechaza una pantalla de más de 48 KB ya compilada. Las fuentes suman unos 2 KB menos.
const MAX_SOURCE = 45 * 1024
const bundle = ['pages/index/index.js', 'pages/index/index.hml', 'pages/index/index.css', 'pages/wearengine.js',
  'common/environment.js', 'common/demo.js', 'common/demo-trip.js']
const weight = bundle.reduce((sum, path) => sum + read(`js/MainAbility/${path}`).length, 0)
assert(weight <= MAX_SOURCE, `la pantalla pesa ${weight} bytes y el reloj admite ${MAX_SOURCE}`)

const { TRIP, DEMO_FRAMES, demoFrame } = new Function(
  (script('common/demo-trip.js') + script('common/demo.js')).replaceAll('export ', '') + '\nreturn { TRIP, DEMO_FRAMES, demoFrame }')()

const body = `const PHONE_PACKAGE = 'x', PHONE_FINGERPRINT = 'x';\n` + source.replace('export default', 'return')
const build = (deps) => new Function(...Object.keys(deps), body)(...Object.values(deps))
const page = (def, refs) => {
  const { data, ...methods } = def
  return Object.assign({}, data, methods, { $refs: refs })
}

const buzzes = []
let receive
class Client {
  setPeerPkgName() {}
  setPeerFingerPrint() {}
  registerReceiver(r) { receive = r.onReceiveMessage }
  unregisterReceiver() {}
}
// Canvas tan limitado como el del reloj: solo lo documentado para lite wearable y sin liberar lo dibujado.
const PATH = ['beginPath', 'moveTo', 'lineTo', 'closePath', 'arc', 'rect']
const PAINT = ['stroke', 'fillRect', 'strokeRect']
const STYLE = ['fillStyle', 'strokeStyle', 'lineWidth']
let stored = 0
let mostStored = 0
const ctx = new Proxy({}, {
  get: (t, k) => {
    if (STYLE.includes(k)) return t[k]
    assert(PATH.includes(k) || PAINT.includes(k), `el canvas del reloj no documenta ${String(k)}`)
    return (...a) => {
      a.forEach((n) => assert(Number.isFinite(n), `${k}: ${a}`))
      if (PAINT.includes(k)) mostStored = Math.max(mostStored, ++stored)
    }
  },
  set: (t, k, v) => { assert(STYLE.includes(k), `el canvas del reloj no documenta ${String(k)}`); t[k] = v; return true },
})
// Solo existe el canvas visible; al cambiar de lado el reloj destruye el otro con todo lo dibujado.
const canvas = (own) => (app.side === own ? { getContext: () => ctx } : undefined)
const refs = { get a() { return canvas(0) }, get b() { return canvas(1) } }
// El tiempo avanza solo cuando la prueba lo pide.
let now = 0
let timers = []
const setTimer = (run, ms) => { const timer = { run, at: now + ms }; timers.push(timer); return timer }
const clearTimer = (timer) => { timers = timers.filter((t) => t !== timer) }
const advance = (ms) => {
  const end = now + ms
  for (;;) {
    const next = timers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at)[0]
    if (!next) break
    clearTimer(next)
    now = next.at
    next.run()
  }
  now = end
}
let screenOn = false
let closed = false
const saved = {}
const watch = {
  P2pClient: Client,
  vibrator: { vibrate: (v) => buzzes.push(v.mode) },
  brightness: { setKeepScreenOn: (v) => { screenOn = v.keepScreenOn } },
  storage: {
    get: (o) => o.success(saved[o.key] ?? o.default),
    set: (o) => { saved[o.key] = o.value },
  },
  app: { terminate: () => { closed = true } },
  DEMO_FRAMES,
  demoFrame,
  setTimeout: setTimer,
  clearTimeout: clearTimer,
}
const launch = (changes = {}, refs = {}) => {
  const opened = page(build({ ...watch, ...changes }), refs)
  opened.onInit()
  advance(500)
  return opened
}

// Aviso de privacidad: sin aceptarlo no hay conexión con el teléfono.
const app = launch({}, refs)
let side = app.side
Object.defineProperty(app, 'side', { get: () => side, set: (next) => { if (next !== side) stored = 0; side = next } })
assert.equal(app.screen, 'notice', 'la primera vez se muestra el aviso')
assert.equal(receive, undefined, 'sin aceptar no se conecta con el teléfono')
app.readPolicy()
assert.equal(app.screen, 'policy')
app.readNotice()
assert.equal(app.screen, 'notice')
app.quit()
assert(closed, 'se puede salir sin aceptar')
app.accept()
assert.equal(app.screen, 'home')
assert(receive, 'al aceptar se conecta')
const link = receive
app.readNotice()
app.accept()
assert.equal(app.screen, 'home', 'el aviso se puede volver a leer')
assert.equal(receive, link, 'volver a leerlo no conecta dos veces')

const again = launch()
assert.equal(again.screen, 'home', 'el aviso aceptado no se repite')
again.onDestroy()
saved.notice = 'otra versión'
assert.equal(launch().screen, 'notice', 'un aviso nuevo se vuelve a mostrar')
for (const storage of [{ get: (o) => o.fail(), set() { throw new Error('sin memoria') } }, { get() { throw new Error('sin memoria') }, set() {} }]) {
  const forgetful = launch({ storage })
  assert.equal(forgetful.screen, 'notice')
  forgetful.accept()
  assert.equal(forgetful.screen, 'home', 'sin memoria la app se puede usar')
  forgetful.onDestroy()
}
saved.notice = '1'
const policy = readFileSync(new URL('qr.swift', import.meta.url), 'utf8').match(/rumbo\/blob\/main\/([^"]+)"/)[1]
assert(existsSync(new URL(`../../${policy}`, import.meta.url)), 'el código QR lleva a un documento del repositorio')

const offline = launch({ P2pClient: class { constructor() { throw new Error('sin Wear Engine') } }, vibrator: {}, brightness: {} })
assert.equal(offline.status, 'Sin conexión con el teléfono', 'sin Wear Engine la app abre y lo dice')
offline.startDemo()
advance(2500)
assert.equal(offline.street, TRIP[0][4], 'la demostración no necesita el teléfono')
advance(DEMO_FRAMES * 2000 + 1200)
assert.equal(offline.dist, 'Llegaste', 'sin vibración ni control de pantalla la guía sigue')
offline.onDestroy()
receive = link

// Entre mensajes pasan 2 s, como en un viaje.
const deliver = (raw) => { receive(raw); advance(2000) }
const send = (m) => deliver(JSON.stringify(m))
let q = 0
const frame = (d, m, i = 0) => ({ k: 'f', q: q++, o: 1, l: 0, c: '2f8cff4a4f5a000000', i, d, m, s: 'Calle 1', x: 0, t: '', e: '10:50', r: 900, p: [[50, 70, 50, 0]], w: [] })
const during = (...list) => { buzzes.length = 0; list.forEach(send); return buzzes.join() }
send({ k: 's' })
assert.equal(during(frame('L', 400), frame('L', 250)), '')
assert.equal(during(frame('L', 190), frame('L', 120)), 'short')
assert.equal(during(frame('L', 45), frame('L', 10)), 'short')
assert.equal(during(frame('L', 35, 1), frame('L', 20, 1)), 'short', 'dos giros cercanos al mismo lado')
assert.equal(during(frame('L', 5, 0), frame('L', 15, 1)), '', 'volver un instante al giro anterior no avisa')
assert.equal(during(...[54, 49, 54, 48, 53, 47].map((m) => frame('L', m, 2))), 'short,short', 'el ruido no repite avisos')
assert.equal(during(frame('R', 500, 3), frame('R', 200, 3)), 'short,short')
assert.equal(during(frame('D', 40, 4)), 'long,long')
assert(screenOn)
advance(15000)
assert.equal(app.trip, 'Sin señal del teléfono')
assert(screenOn, 'un corte breve no apaga la pantalla')
advance(45000)
assert(!screenOn, 'sin teléfono no se gasta la batería')
send(frame('D', 30, 4))
assert(screenOn)
assert.equal(during({ k: 'x', a: 1, n: 10 }, { k: 'x', a: 1, n: 10 }), 'long,long', 'el final repetido no vibra')
assert.equal(app.street, `Recibidos ${app.count} de 10`)
assert(!screenOn)
send({ k: 's' })
assert.equal(app.dist, 'Rumbo', 'un viaje nuevo borra el anterior')
q = 50
send(frame('L', 300, 9))
q = 0
assert.equal(during(frame('L', 150, 0)), 'short', 'avisa aunque se pierda el mensaje de inicio')
assert.equal(app.distance(1960), '2,0 km')
receive('basura')
send({ ...frame('L', 400, 9), l: 1, c: '112233445566ffeedd' })
assert.deepEqual([app.route, app.road, app.paper], ['#112233', '#445566', '#ffeedd'])
assert.equal(app.color, '#101216', 'de día, texto oscuro')
assert.notEqual(ctx.strokeStyle, '#ffffff', 'la flecha se ve sobre fondo claro')
send(frame('L', 400, 9))
assert.equal(app.color, '#ffffff', 'de noche, texto claro')
send({ ...frame('r', 300), s: '' })
assert.equal(app.street, 'Leve a la derecha', 'una calle sin nombre muestra la maniobra')
send({ ...frame('R', 90), t: 'L' })
assert.equal(app.trip, 'Luego: izquierda')
send({ ...frame('R', 400), t: 'L' })
assert.equal(app.trip, '10:50  900 m', 'lejos del giro importa más la llegada')
send({ ...frame('O', 300), x: 2 })
assert.equal(app.street, 'Salida 2 Calle 1')

// Demostración: el mismo camino que un viaje real, sin teléfono.
send({ k: 'x', a: 0, n: 0 })
app.leave()
assert.equal(app.screen, 'home', 'terminado el viaje, un toque vuelve al inicio')
for (let i = 0; i < DEMO_FRAMES; i++) {
  const f = demoFrame(i)
  assert([...f.p, ...f.w].every((line) => line.length >= 4 && line.length % 2 === 0 && line.every((n) => n >= 0 && n <= 100)), `cuadro ${i} de la demostración`)
  assert(f.p.length > 0 && f.w.length > 0, `cuadro ${i} sin mapa`)
}
assert.equal(demoFrame(DEMO_FRAMES - 1).d, 'D', 'la demostración termina en el destino')
for (let round = 0; round < 2; round++) {
  buzzes.length = 0
  app.startDemo()
  assert.deepEqual([app.screen, app.demo, app.street, app.trip], ['trip', true, 'Demostración', 'Toca para salir'])
  advance(2500)
  assert.equal(app.street, 'Calle 5B')
  assert(screenOn, 'la demostración mantiene la pantalla encendida')
  advance(DEMO_FRAMES * 2000 + 1200) // la última vibración llega después del final
  assert.deepEqual([app.dist, app.street, app.count], ['Llegaste', 'Fin de la demostración', DEMO_FRAMES])
  assert.equal(buzzes.join(), 'short,short,short,short,short,short,short,short,long,long,long,long', 'avisa dos giros a la derecha y la llegada')
  assert(!screenOn)
  app.leave()
  assert.deepEqual([app.screen, app.demo], ['home', false])
}
app.startDemo()
advance(9000)
app.leave()
assert(!screenOn, 'al salir de la demostración la pantalla se puede apagar')
buzzes.length = 0
advance(120000)
assert.deepEqual([app.screen, buzzes.length], ['home', 0], 'la demostración no sigue después de salir')
app.startDemo()
advance(9000)
send({ k: 'x', a: 1, n: 10 })
assert(app.demo, 'el final repetido de un viaje anterior no corta la demostración')
q = 0
send(frame('L', 300))
assert.deepEqual([app.demo, app.street, app.count], [false, 'Calle 1', 1], 'un viaje real reemplaza la demostración')
app.leave()
assert.equal(app.screen, 'trip', 'un roce no saca del viaje')
advance(5000)
assert.equal(app.street, 'Calle 1', 'la demostración reemplazada no vuelve')
send({ k: 'x', a: 0, n: 1 })
app.leave()
app.readNotice()
send(frame('L', 300))
assert.equal(app.screen, 'trip', 'un viaje que empieza tapa el aviso')

const rides = readFileSync(process.argv[2], 'utf8').trim().split('\n')
send({ k: 's' })
buzzes.length = 0
rides.forEach(deliver)
assert.equal(app.count, rides.length)
assert(buzzes.length > 0)
assert(mostStored <= 300, `${mostStored} trazos guardados en un canvas: unos miles reinician un GT 6`)
console.log(`Correcto: ${rides.length} cuadros reales dibujados, ${buzzes.length} vibraciones, máximo ${mostStored} trazos por canvas, pantalla de ${weight} bytes`)

if (process.argv[3]) {
  writeFileSync(process.argv[3], `<!doctype html><meta charset="utf-8"><title>Vista previa de Rumbo</title>
<style>body{margin:0;background:#1b1d22;color:#ddd;font:16px sans-serif;display:grid;place-items:center;min-height:100vh}
#w{position:relative;width:454px;height:454px;border-radius:50%;overflow:hidden;background:#000;box-shadow:0 0 0 14px #3a3d45}
#c{width:454px;height:454px}#w div{position:absolute;text-align:center;white-space:nowrap;overflow:hidden}
#dist{left:167px;width:200px;top:34px;font-size:44px}#street{left:62px;width:330px;top:90px;font-size:26px;color:#fff}
#trip{left:97px;width:260px;top:390px;font-size:24px;color:#b4b4bc}input{width:454px}</style>
<div id="w"><canvas id="c" width="466" height="466"></canvas><div id="dist"></div><div id="street"></div><div id="trip"></div></div>
<label>Cuadro <span id="n"></span><br><input id="r" type="range" min="0" max="${rides.length - 1}" value="0"></label>
<label><input id="l" type="checkbox" style="width:auto"> Mapa de día</label>
<script>
const rides=${JSON.stringify(rides)};
const def=(function(P2pClient,vibrator,brightness){${body}})(null,{vibrate(){}},{setKeepScreenOn(){}});
const {data,...methods}=def,c=document.getElementById('c');
const app=Object.assign({count:0,frames:0,theme:null,colors:'',sequence:-1,maneuver:-1,alerted:0},data,methods,{$refs:{a:c,b:c}});
const go=(i)=>{const m=JSON.parse(rides[i]);if(document.getElementById('l').checked){m.l=1;m.c='0b63d8b4b9c2f4f4f0'}app.receive(JSON.stringify(m));document.getElementById('street').style.color=app.ink;document.getElementById('trip').style.color=app.soft;for(const k of ['dist','street','trip'])document.getElementById(k).textContent=app[k];
document.getElementById('dist').style.color=app.color;document.getElementById('n').textContent=i;document.getElementById('r').value=i};
let i=0,timer=setInterval(()=>{go(i);i=(i+1)%rides.length},400);
document.getElementById('r').oninput=(e)=>{clearInterval(timer);go(+e.target.value)};window.go=(n)=>{clearInterval(timer);go(n)};go(0)
</script>`)
}

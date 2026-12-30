// Ejecuta la lógica real de la página con los mensajes de un viaje y genera una vista previa.
//   node watch/tools/check.mjs viaje.jsonl docs/preview.html
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'

const source = readFileSync(new URL('../entry/src/main/js/MainAbility/pages/index/index.js', import.meta.url), 'utf8')
assert(!/(^|[=(,:\s])\/(?![/*\s])[^/\n]+\/[gimuy]*[.,;)\s]/m.test(source), 'el motor del reloj no admite regex')
const body = `const PHONE_PACKAGE = 'x', PHONE_FINGERPRINT = 'x';\n` + source.replace(/^import .*$/gm, '').replace('export default', 'return')
const build = (deps) => new Function('P2pClient', 'vibrator', 'brightness', 'setTimeout', 'clearTimeout', body)(...deps)
const page = (def, ctx) => {
  const { data, ...methods } = def
  return Object.assign({}, data, methods, { $refs: { a: { getContext: () => ctx }, b: { getContext: () => ctx } } })
}

const buzzes = []
let receive
class Client {
  setPeerPkgName() {}
  setPeerFingerPrint() {}
  registerReceiver(r) { receive = r.onReceiveMessage }
  unregisterReceiver() {}
}
const ctx = new Proxy({}, {
  get: (t, k) => t[k] ?? ((...a) => a.forEach((n) => assert(Number.isFinite(n), `${String(k)}: ${a}`))),
  set: (t, k, v) => { t[k] = v; return true },
})
// Los temporizadores largos (vigilancia) esperan a `silence`; los demás se disparan al instante.
let screenOn = false
let pending = null
const silence = () => { const f = pending; pending = null; f() }
const app = page(build([Client, { vibrate: (v) => buzzes.push(v.mode) }, { setKeepScreenOn: (v) => { screenOn = v.keepScreenOn } },
  (f, ms) => { if (ms < 5000) f(); else pending = f }, () => { pending = null }]), ctx)
app.onInit()

const send = (m) => receive(JSON.stringify(m))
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
silence()
assert.equal(app.trip, 'Sin señal del iPhone')
assert(screenOn, 'un corte breve no apaga la pantalla')
silence()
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

const rides = readFileSync(process.argv[2], 'utf8').trim().split('\n')
send({ k: 's' })
buzzes.length = 0
rides.forEach((r) => receive(r))
assert.equal(app.count, rides.length)
assert(buzzes.length > 0)
console.log(`Correcto: ${rides.length} cuadros reales dibujados, ${buzzes.length} vibraciones`)

if (process.argv[3]) {
  writeFileSync(process.argv[3], `<!doctype html><meta charset="utf-8"><title>Vista previa de Rumbo</title>
<style>body{margin:0;background:#1b1d22;color:#ddd;font:16px sans-serif;display:grid;place-items:center;min-height:100vh}
#w{position:relative;width:454px;height:454px;border-radius:50%;overflow:hidden;background:#000;box-shadow:0 0 0 14px #3a3d45}
#w div{position:absolute;text-align:center;white-space:nowrap;overflow:hidden}
#dist{left:177px;width:170px;top:34px;font-size:44px}#street{left:62px;width:330px;top:90px;font-size:26px;color:#fff}
#trip{left:97px;width:260px;top:390px;font-size:24px;color:#b4b4bc}input{width:454px}</style>
<div id="w"><canvas id="c" width="454" height="454"></canvas><div id="dist"></div><div id="street"></div><div id="trip"></div></div>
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

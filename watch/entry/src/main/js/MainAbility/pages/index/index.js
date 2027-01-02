import { P2pClient } from '../wearengine.js'
import vibrator from '@system.vibrator'
import brightness from '@system.brightness'
import storage from '@system.storage'
import app from '@system.app'
import { PHONE_PACKAGE, PHONE_FINGERPRINT } from '../../common/environment.js'
import { DEMO_FRAMES, demoFrame } from '../../common/demo.js'

// Motor JS muy limitado: sin expresiones regulares y con el mínimo de objetos nuevos.
// El canvas usa píxeles reales; el CSS, medidas de diseño que el reloj escala.
var SIZE = 466
var UNIT = SIZE / 100
var TOP = 135 // franja superior: maniobra
var BOTTOM = 390 // franja inferior: llegada
// El canvas guarda cada trazo hasta destruirse y unos miles reinician el reloj: se cambia por uno nuevo.
var SWAP_EVERY = 20
var SILENCE = 15000 // ms sin mensajes para avisar que se perdió el teléfono
var RELEASE = 45000 // ms adicionales para dejar de mantener la pantalla encendida
var ALERTS = [200, 50]
var DEMO_INTRO = 2500 // ms para leer cómo salir de la demostración
var DEMO_PACE = 2000 // ms entre cuadros, como en un viaje real
// Cámbiala cuando cambie docs/PRIVACY.md: así el reloj vuelve a mostrar el aviso.
var NOTICE = '1'

// Colores del texto según el fondo; los del mapa los elige cada persona en el iPhone.
var NIGHT = {
  ink: '#ffffff', soft: '#b4b4bc', near: '#ffc700', now: '#ff6a3d'
}
var DAY = {
  ink: '#101216', soft: '#4a4f5a', near: '#a34f00', now: '#c81e1e'
}

// Flechas como líneas en una caja de 60 x 60; el último tramo lleva la punta.
var ARROWS = {
  L: [44, 56, 44, 24, 10, 24],
  R: [16, 56, 16, 24, 50, 24],
  l: [40, 56, 40, 34, 14, 8],
  r: [20, 56, 20, 34, 46, 8],
  h: [42, 56, 42, 10, 12, 44],
  j: [18, 56, 18, 10, 48, 44],
  U: [46, 56, 46, 10, 16, 10, 16, 46],
  O: [30, 58, 30, 46]
}

// Para calles sin nombre en OpenStreetMap
var NAMES = {
  L: 'Gira a la izquierda',
  R: 'Gira a la derecha',
  l: 'Leve a la izquierda',
  r: 'Leve a la derecha',
  h: 'Cerrado a la izquierda',
  j: 'Cerrado a la derecha',
  U: 'Haz un retorno',
  O: 'Rotonda',
  D: 'Destino'
}

// Segundo giro cuando viene pegado al primero
var THEN = {
  L: 'izquierda',
  R: 'derecha',
  l: 'leve izquierda',
  r: 'leve derecha',
  h: 'izquierda',
  j: 'derecha',
  U: 'retorno',
  O: 'rotonda'
}

export default {
  data: {
    screen: '', // '' mientras abre, 'notice', 'policy', 'home' o 'trip'
    accepted: false,
    status: 'Inicia la ruta en tu teléfono',
    demo: false,
    side: 0,
    dist: 'Rumbo',
    color: '#ffffff',
    ink: '#ffffff',
    soft: '#b4b4bc',
    street: '',
    trip: ''
  },

  onInit() {
    var page = this
    this.restart()
    this.awake = false
    this.theme = NIGHT
    this.colors = ''
    this.route = '#2f8cff'
    this.road = '#4a4f5a'
    this.paper = '#000000'
    this.count = 0
    this.frames = 0
    this.last = 0
    this.active = false
    this.client = null
    // Conectar durante el arranque congela algunos modelos.
    this.starter = setTimeout(function () { page.begin() }, 500)
  },

  begin() {
    var page = this
    try {
      storage.get({
        key: 'notice',
        default: '',
        success: function (value) { page.open(value === NOTICE) },
        fail: function () { page.open(false) }
      })
    } catch (e) {
      this.open(false)
    }
  },

  // Sin aceptar el aviso, el reloj no se conecta con el teléfono.
  open(accepted) {
    this.accepted = accepted
    this.screen = accepted ? 'home' : 'notice'
    if (accepted) this.connect()
  },

  accept() {
    if (this.accepted) {
      this.screen = 'home'
      return
    }
    // Si no se puede guardar, el aviso sale otra vez al abrir; no impide usar la app.
    try { storage.set({ key: 'notice', value: NOTICE }) } catch (e) {}
    this.open(true)
  },

  readNotice() {
    this.screen = 'notice'
  },

  readPolicy() {
    this.screen = 'policy'
  },

  quit() {
    app.terminate()
  },

  connect() {
    var page = this
    // Un reloj sin Wear Engine lanza un error, que sin atrapar deja la pantalla en negro.
    try {
      var client = new P2pClient()
      client.setPeerPkgName(PHONE_PACKAGE)
      client.setPeerFingerPrint(PHONE_FINGERPRINT)
      client.registerReceiver({
        onSuccess: function () {},
        onFailure: function () { page.status = 'Sin conexión con el teléfono' },
        onReceiveMessage: function (data) {
          if (data && !data.isFileType) page.receive(data)
        }
      })
      this.client = client
    } catch (e) {
      this.status = 'Sin conexión con el teléfono'
    }
  },

  receive(raw) {
    var m
    try {
      m = JSON.parse(raw)
    } catch (e) {
      return
    }
    // Un viaje real reemplaza la demostración; el final repetido de uno anterior, no.
    if (this.demo) {
      if (m.k === 'x') return
      this.stopDemo()
    }
    this.handle(m)
  },

  handle(m) {
    if (m.k === 's') {
      this.count = 0
      this.restart()
      this.screen = 'trip'
      this.side = 1 - this.side // Un canvas nuevo, sin el mapa del viaje anterior
      this.dist = 'Rumbo'
      this.color = this.theme.ink
      this.street = 'Calculando'
      this.trip = ''
    } else if (m.k === 'f') {
      this.count++
      this.watchdog()
      this.show(m)
    } else if (m.k === 'x') {
      this.finish(m)
    }
  },

  startDemo() {
    var page = this
    this.demo = true
    this.handle({ k: 's' })
    this.street = 'Demostración'
    this.trip = 'Toca para salir'
    this.player = setTimeout(function () { page.play(0) }, DEMO_INTRO)
  },

  // La demostración pasa por el mismo camino que un viaje: dibuja, vibra y mantiene la pantalla encendida.
  play(index) {
    var page = this
    if (index < DEMO_FRAMES) {
      this.handle(demoFrame(index))
      this.player = setTimeout(function () { page.play(index + 1) }, DEMO_PACE)
    } else {
      this.handle({ k: 'x', a: 1, n: index })
      this.street = 'Fin de la demostración'
      this.trip = 'Toca para salir'
    }
  },

  stopDemo() {
    clearTimeout(this.player)
    clearTimeout(this.timer)
    if (this.awake) this.keepOn(false)
    this.demo = false
    this.active = false
    this.count = 0
    this.restart()
  },

  // Un toque durante un viaje real no hace nada: puede ser un roce al conducir.
  leave() {
    if (this.demo) this.stopDemo()
    else if (this.active) return
    this.screen = 'home'
  },

  restart() {
    this.sequence = -1
    this.maneuver = -1
    this.alerted = 0
  },

  show(m) {
    this.active = true
    if (this.screen !== 'trip') this.screen = 'trip'
    if (this.awake !== (m.o === 1)) this.keepOn(m.o === 1)
    this.alert(m)
    var dist = this.distance(m.m)
    var theme = m.l === 1 ? DAY : NIGHT
    if (this.theme !== theme) {
      this.theme = theme
      this.ink = theme.ink
      this.soft = theme.soft
    }
    if (m.c !== this.colors) {
      this.colors = m.c
      this.route = '#' + m.c.substring(0, 6)
      this.road = '#' + m.c.substring(6, 12)
      this.paper = '#' + m.c.substring(12, 18)
    }
    var color = m.m > ALERTS[0] ? theme.ink : m.m > ALERTS[1] ? theme.near : theme.now
    var street = m.s || NAMES[m.d] || ''
    if (m.d === 'O' && m.x > 0) street = 'Salida ' + m.x + ' ' + m.s
    var trip = m.e + '  ' + this.distance(m.r)
    if (THEN[m.t] && m.m <= ALERTS[0]) trip = 'Luego: ' + THEN[m.t]
    if (this.dist !== dist) this.dist = dist
    if (this.color !== color) this.color = color
    if (this.street !== street) this.street = street
    if (this.trip !== trip) this.trip = trip

    this.frames++
    if (this.frames % SWAP_EVERY === 0) {
      var page = this
      this.side = 1 - this.side
      setTimeout(function () { page.draw(m) }, 60)
    } else {
      this.draw(m)
    }
  },

  // Solo los métodos documentados para lite wearable: `fill` y `clearRect` no lo están.
  draw(m) {
    var canvas = this.side === 0 ? this.$refs.a : this.$refs.b
    if (!canvas) return
    var c = canvas.getContext('2d')
    var theme = this.theme
    var i
    c.fillStyle = this.paper
    c.fillRect(0, 0, SIZE, SIZE)
    this.pen(c, this.road, 5)
    for (i = 0; i < m.w.length; i++) this.trace(c, m.w[i], UNIT, 0, 0)
    c.stroke()
    this.pen(c, this.route, 12)
    for (i = 0; i < m.p.length; i++) this.trace(c, m.p[i], UNIT, 0, 0)
    c.stroke()

    // Usuario, siempre en (50, 70) y mirando hacia arriba
    this.pen(c, theme.ink, 5)
    this.wedge(c, 233, 304, 215, 344, 233, 334)
    this.wedge(c, 233, 304, 233, 334, 251, 344)
    c.stroke()

    c.fillStyle = this.paper
    c.fillRect(0, 0, SIZE, TOP)
    c.fillRect(0, BOTTOM, SIZE, SIZE - BOTTOM)
    this.arrow(c, m.d, theme.ink)
  },

  // Entre `pen` y `stroke` caben muchas líneas del mismo color: así cuentan como un solo trazo.
  pen(c, color, width) {
    c.strokeStyle = color
    c.lineWidth = width
    c.beginPath()
  },

  trace(c, p, scale, x, y) {
    c.moveTo(x + p[0] * scale, y + p[1] * scale)
    for (var i = 2; i < p.length; i += 2) c.lineTo(x + p[i] * scale, y + p[i + 1] * scale)
  },

  // Triángulo relleno con líneas desde la punta hasta la base, de (ax, ay) a (bx, by)
  wedge(c, x, y, ax, ay, bx, by) {
    for (var i = 0; i <= 6; i++) {
      c.moveTo(x, y)
      c.lineTo(ax + (bx - ax) * i / 6, ay + (by - ay) * i / 6)
    }
  },

  arrow(c, turn, ink) {
    var x = 115
    var y = 29
    if (turn === 'D' || turn === 'O') {
      this.pen(c, ink, 8)
      c.arc(x + 30, y + 28, 18, 0, 6.28)
      c.stroke()
    }
    if (turn === 'D') {
      this.pen(c, ink, 8)
      c.arc(x + 30, y + 28, 4, 0, 6.28)
      c.stroke()
    }
    var p = ARROWS[turn]
    if (!p) return
    this.pen(c, ink, 9)
    this.trace(c, p, 1, x, y)
    c.stroke()
    if (turn === 'O') return

    var n = p.length
    var dx = p[n - 2] - p[n - 4]
    var dy = p[n - 1] - p[n - 3]
    var size = Math.sqrt(dx * dx + dy * dy)
    dx = dx / size
    dy = dy / size
    var ex = x + p[n - 2]
    var ey = y + p[n - 1]
    this.pen(c, ink, 6)
    this.wedge(c, ex + dx * 12, ey + dy * 12,
      ex - dx * 8 - dy * 15, ey - dy * 8 + dx * 15,
      ex - dx * 8 + dy * 15, ey - dy * 8 - dx * 15)
    c.stroke()
  },

  // Izquierda: 1 corta. Derecha: 2 cortas. Otras: 1 larga. Llegada: 2 largas.
  alert(m) {
    // La secuencia vuelve a empezar con cada viaje, aunque se pierda el mensaje de inicio.
    if (m.q < this.sequence) this.restart()
    this.sequence = m.q
    // Al pasar un giro, el ruido del GPS puede volver a mostrar el anterior: ya se avisó.
    if (m.i < this.maneuver) return
    if (m.i > this.maneuver) {
      this.maneuver = m.i
      this.alerted = 0
    }
    var level = 0
    while (level < ALERTS.length && m.m <= ALERTS[level]) level++
    if (level <= this.alerted) return
    this.alerted = level
    if (m.d === 'L' || m.d === 'l' || m.d === 'h') this.buzz('short', 1)
    else if (m.d === 'R' || m.d === 'r' || m.d === 'j') this.buzz('short', 2)
    else this.buzz('long', m.d === 'D' ? 2 : 1)
  },

  buzz(mode, times) {
    var page = this
    // Si el reloj no puede vibrar o dejar la pantalla encendida, la guía sigue.
    try { vibrator.vibrate({ mode: mode }) } catch (e) {}
    if (times > 1) setTimeout(function () { page.buzz(mode, 1) }, mode === 'long' ? 1200 : 350)
  },

  distance(meters) {
    if (meters >= 1000) {
      var tenths = Math.round(meters / 100)
      return Math.floor(tenths / 10) + ',' + (tenths % 10) + ' km'
    }
    return (meters > 50 ? Math.round(meters / 10) * 10 : meters) + ' m'
  },

  watchdog() {
    var page = this
    clearTimeout(this.timer)
    this.timer = setTimeout(function () {
      page.trip = 'Sin señal del teléfono'
      page.timer = setTimeout(function () { page.keepOn(false) }, RELEASE)
    }, SILENCE)
  },

  finish(m) {
    clearTimeout(this.timer)
    this.keepOn(false)
    // Un final repetido no debe volver a vibrar.
    if (m.a === 1 && this.active) this.buzz('long', 2)
    this.active = false
    this.dist = m.a === 1 ? 'Llegaste' : 'Fin'
    this.color = this.theme.ink
    this.street = 'Recibidos ' + this.count + ' de ' + m.n
    this.trip = ''
  },

  keepOn(on) {
    this.awake = on
    try {
      brightness.setKeepScreenOn({ keepScreenOn: on, success: function () {}, fail: function () {} })
    } catch (e) {}
  },

  onDestroy() {
    clearTimeout(this.starter)
    clearTimeout(this.player)
    clearTimeout(this.timer)
    this.keepOn(false)
    if (this.client) this.client.unregisterReceiver({ onSuccess: function () {}, onFailure: function () {} })
  }
}

import { P2pClient } from '../wearengine.js'
import vibrator from '@system.vibrator'
import brightness from '@system.brightness'
import { PHONE_PACKAGE, PHONE_FINGERPRINT } from '../../common/environment.js'

// Motor JS muy limitado: sin expresiones regulares y con el mínimo de objetos nuevos.
var SIZE = 454
var UNIT = SIZE / 100
var TOP = 132 // franja superior: maniobra
var BOTTOM = 390 // franja inferior: llegada
var SWAP_EVERY = 20 // el canvas acumula dibujos: cada tantos cuadros se cambia por uno nuevo
var SILENCE = 15000 // ms sin mensajes para avisar que se perdió el teléfono
var RELEASE = 45000 // ms adicionales para dejar de mantener la pantalla encendida
var ALERTS = [200, 50]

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
    side: 0,
    dist: 'Rumbo',
    color: '#ffffff',
    ink: '#ffffff',
    soft: '#b4b4bc',
    street: 'Inicia la ruta',
    trip: 'en el iPhone'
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
    this.client = new P2pClient()
    this.client.setPeerPkgName(PHONE_PACKAGE)
    this.client.setPeerFingerPrint(PHONE_FINGERPRINT)
    // Conectar durante el arranque congela algunos modelos.
    this.starter = setTimeout(function () {
      page.client.registerReceiver({
        onSuccess: function () {},
        onFailure: function () { page.trip = 'Sin conexión' },
        onReceiveMessage: function (data) {
          if (data && !data.isFileType) page.receive(data)
        }
      })
    }, 500)
  },

  receive(raw) {
    var m
    try {
      m = JSON.parse(raw)
    } catch (e) {
      return
    }
    if (m.k === 's') {
      this.count = 0
      this.restart()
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

  restart() {
    this.sequence = -1
    this.maneuver = -1
    this.alerted = 0
  },

  show(m) {
    this.active = true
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

  draw(m) {
    var canvas = this.side === 0 ? this.$refs.a : this.$refs.b
    if (!canvas) return
    var c = canvas.getContext('2d')
    var theme = this.theme
    var i
    c.fillStyle = this.paper
    c.fillRect(0, 0, SIZE, SIZE)
    for (i = 0; i < m.w.length; i++) this.line(c, m.w[i], UNIT, 0, 0, this.road, 5)
    for (i = 0; i < m.p.length; i++) this.line(c, m.p[i], UNIT, 0, 0, this.route, 12)

    // Usuario, siempre en (50, 70) y mirando hacia arriba
    c.fillStyle = theme.ink
    c.beginPath()
    c.moveTo(227, 296)
    c.lineTo(245, 336)
    c.lineTo(227, 326)
    c.lineTo(209, 336)
    c.closePath()
    c.fill()

    c.fillStyle = this.paper
    c.fillRect(0, 0, SIZE, TOP)
    c.fillRect(0, BOTTOM, SIZE, SIZE - BOTTOM)
    this.arrow(c, m.d, theme.ink)
  },

  line(c, p, scale, x, y, color, width) {
    c.strokeStyle = color
    c.lineWidth = width
    c.beginPath()
    c.moveTo(x + p[0] * scale, y + p[1] * scale)
    for (var i = 2; i < p.length; i += 2) c.lineTo(x + p[i] * scale, y + p[i + 1] * scale)
    c.stroke()
  },

  arrow(c, turn, ink) {
    var x = 112
    var y = 28
    if (turn === 'D' || turn === 'O') {
      c.strokeStyle = ink
      c.lineWidth = 8
      c.beginPath()
      c.arc(x + 30, y + 28, 18, 0, 6.28)
      c.stroke()
    }
    if (turn === 'D') {
      c.fillStyle = ink
      c.beginPath()
      c.arc(x + 30, y + 28, 7, 0, 6.28)
      c.fill()
    }
    var p = ARROWS[turn]
    if (!p) return
    this.line(c, p, 1, x, y, ink, 9)
    if (turn === 'O') return

    var n = p.length
    var dx = p[n - 2] - p[n - 4]
    var dy = p[n - 1] - p[n - 3]
    var size = Math.sqrt(dx * dx + dy * dy)
    dx = dx / size
    dy = dy / size
    var ex = x + p[n - 2]
    var ey = y + p[n - 1]
    c.fillStyle = ink
    c.beginPath()
    c.moveTo(ex + dx * 12, ey + dy * 12)
    c.lineTo(ex - dx * 8 - dy * 15, ey - dy * 8 + dx * 15)
    c.lineTo(ex - dx * 8 + dy * 15, ey - dy * 8 - dx * 15)
    c.closePath()
    c.fill()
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
    vibrator.vibrate({ mode: mode })
    if (times > 1) setTimeout(function () { vibrator.vibrate({ mode: mode }) }, mode === 'long' ? 1200 : 350)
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
      page.trip = 'Sin señal del iPhone'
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
    brightness.setKeepScreenOn({ keepScreenOn: on, success: function () {}, fail: function () {} })
  },

  onDestroy() {
    clearTimeout(this.starter)
    clearTimeout(this.timer)
    this.keepOn(false)
    this.client.unregisterReceiver({ onSuccess: function () {}, onFailure: function () {} })
  }
}

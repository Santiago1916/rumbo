import { TRIP } from './demo-trip.js'

export var DEMO_FRAMES = TRIP.length

// El mismo cuadro que enviaría el teléfono: docs/PROTOCOL.md.
export function demoFrame(index) {
  var f = TRIP[index]
  return {
    k: 'f', q: index, o: 1, l: 0, c: '2f8cff4a4f5a000000', e: '10:50', x: 0, t: '',
    d: f[0], i: f[1], m: f[2], r: f[3], s: f[4], p: unpack(f[5]), w: unpack(f[6])
  }
}

// Un carácter por coordenada y un espacio al final de cada línea.
function unpack(text) {
  var lines = []
  var line = []
  for (var i = 0; i < text.length; i++) {
    var n = text.charCodeAt(i) - 35
    if (n < 0) {
      lines.push(line)
      line = []
    } else {
      line.push(n > 91 ? n - 35 : n)
    }
  }
  return lines
}

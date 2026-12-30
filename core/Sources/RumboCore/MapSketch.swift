import Foundation

/// Mapa parcial en líneas, girado con el rumbo hacia arriba.
/// Cuadrícula de 0 a 100 en ambos ejes; el usuario está siempre en (50, 70).
public enum MapSketch {
    static let size = 100.0
    static let user = Point(x: 50, y: 70)

    public static func lines(
        _ path: [Coordinate], center: Coordinate, heading: Double, metersPerUnit: Double
    ) -> [[Int]] {
        let angle = heading * .pi / 180
        let projected = path.map { c -> Point in
            let m = Geo.offset(from: center, to: c)
            return Point(
                x: user.x + (m.x * cos(angle) - m.y * sin(angle)) / metersPerUnit,
                y: user.y - (m.x * sin(angle) + m.y * cos(angle)) / metersPerUnit
            )
        }
        return clip(projected).compactMap { line in
            var flat: [Int] = []
            for p in simplify(line, tolerance: 0.8) {
                let x = Int(p.x.rounded()), y = Int(p.y.rounded())
                if flat.count >= 2, flat[flat.count - 2] == x, flat[flat.count - 1] == y { continue }
                flat += [x, y]
            }
            return flat.count >= 4 ? flat : nil
        }
    }

    /// Recorta al cuadro y parte la línea cada vez que sale de él.
    static func clip(_ points: [Point]) -> [[Point]] {
        var result: [[Point]] = []
        var current: [Point] = []
        for (a, b) in zip(points, points.dropFirst()) {
            guard let (start, end) = clip(a, b) else {
                if current.count > 1 { result.append(current) }
                current = []
                continue
            }
            if current.last != start {
                if current.count > 1 { result.append(current) }
                current = [start]
            }
            current.append(end)
        }
        if current.count > 1 { result.append(current) }
        return result
    }

    /// Liang–Barsky.
    private static func clip(_ a: Point, _ b: Point) -> (Point, Point)? {
        let dx = b.x - a.x, dy = b.y - a.y
        var t0 = 0.0, t1 = 1.0
        for (p, q) in [(-dx, a.x), (dx, size - a.x), (-dy, a.y), (dy, size - a.y)] {
            if p == 0 {
                if q < 0 { return nil }
            } else if p < 0 {
                t0 = max(t0, q / p)
            } else {
                t1 = min(t1, q / p)
            }
        }
        guard t0 <= t1 else { return nil }
        // Conservar los extremos exactos evita partir líneas por redondeo.
        let start = t0 == 0 ? a : Point(x: a.x + dx * t0, y: a.y + dy * t0)
        let end = t1 == 1 ? b : Point(x: a.x + dx * t1, y: a.y + dy * t1)
        return (start, end)
    }

    /// Douglas–Peucker.
    static func simplify(_ line: [Point], tolerance: Double) -> [Point] {
        guard line.count > 2, let a = line.first, let b = line.last else { return line }
        let dx = b.x - a.x, dy = b.y - a.y
        let length = hypot(dx, dy)
        var worst = 0.0, index = 0
        for i in 1..<(line.count - 1) {
            let p = line[i]
            let d = length > 0
                ? abs((p.x - a.x) * dy - (p.y - a.y) * dx) / length
                : hypot(p.x - a.x, p.y - a.y)
            if d > worst { worst = d; index = i }
        }
        if worst <= tolerance { return [a, b] }
        return simplify(Array(line[...index]), tolerance: tolerance).dropLast()
            + simplify(Array(line[index...]), tolerance: tolerance)
    }
}

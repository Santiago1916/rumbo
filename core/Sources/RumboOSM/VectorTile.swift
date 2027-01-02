import Foundation
import RumboCore

/// Lector mínimo de Mapbox Vector Tile: solo las calles de la capa `transportation`.
enum VectorTile {
    struct ID: Hashable {
        let zoom, x, y: Int

        init(zoom: Int, x: Int, y: Int) {
            self.zoom = zoom
            self.x = x
            self.y = y
        }

        init(_ c: Coordinate, zoom: Int) {
            let side = Double(1 << zoom)
            let y = (1 - asinh(tan(c.lat * .pi / 180)) / .pi) / 2
            self.init(zoom: zoom, x: Int((c.lon + 180) / 360 * side), y: Int(y * side))
        }

        /// Posición dentro del cuadro, con `x` e `y` de 0 a 1.
        func coordinate(_ px: Double, _ py: Double) -> Coordinate {
            let side = Double(1 << zoom)
            return Coordinate(
                lat: atan(sinh(.pi * (1 - 2 * (Double(y) + py) / side))) * 180 / .pi,
                lon: (Double(x) + px) / side * 360 - 180
            )
        }
    }

    enum Failure: Error { case corrupt }

    private static let streets: Set<String> = ["motorway", "trunk", "primary", "secondary", "tertiary", "minor"]

    static func streets(in data: Data, tile: ID) throws -> [[Coordinate]] {
        var result: [[Coordinate]] = []
        var reader = Reader(data)
        while let field = try reader.next() {
            if case let (3, .bytes(layer)) = field { result += try readLayer(layer, tile) }
        }
        return result
    }

    private static func readLayer(_ data: Data, _ tile: ID) throws -> [[Coordinate]] {
        var name = "", keys: [String] = [], values: [String] = [], features: [Data] = [], extent = 4096.0
        var reader = Reader(data)
        while let field = try reader.next() {
            switch field {
            case let (1, .bytes(text)): name = String(decoding: text, as: UTF8.self)
            case let (2, .bytes(feature)): features.append(feature)
            case let (3, .bytes(text)): keys.append(String(decoding: text, as: UTF8.self))
            case let (4, .bytes(value)): values.append(try readText(value))
            case let (5, .number(size)): extent = Double(size)
            default: break
            }
        }
        guard name == "transportation", extent > 0, let classKey = keys.firstIndex(of: "class") else { return [] }
        return try features.flatMap { feature -> [[Coordinate]] in
            var tags: [UInt64] = [], geometry: [UInt64] = [], type: UInt64 = 0
            var reader = Reader(feature)
            while let field = try reader.next() {
                switch field {
                case let (2, .bytes(packed)): tags = try Reader.numbers(packed)
                case let (3, .number(value)): type = value
                case let (4, .bytes(packed)): geometry = try Reader.numbers(packed)
                default: break
                }
            }
            let isStreet = stride(from: 0, to: tags.count - 1, by: 2).contains {
                tags[$0] == UInt64(classKey) && tags[$0 + 1] < UInt64(values.count) && streets.contains(values[Int(tags[$0 + 1])])
            }
            guard type == 2, isStreet else { return [] }
            return try lines(geometry).map { $0.map { tile.coordinate($0.x / extent, $0.y / extent) } }
        }
    }

    private static func readText(_ data: Data) throws -> String {
        var reader = Reader(data)
        while let field = try reader.next() {
            if case let (1, .bytes(text)) = field { return String(decoding: text, as: UTF8.self) }
        }
        return ""
    }

    /// Órdenes "mover" (1) y "trazar" (2), con desplazamientos relativos en zigzag.
    private static func lines(_ commands: [UInt64]) throws -> [[Point]] {
        var result: [[Point]] = []
        var x = 0, y = 0, i = 0
        func signed(_ n: UInt64) -> Int { Int(truncatingIfNeeded: n >> 1) ^ -Int(truncatingIfNeeded: n & 1) }
        while i < commands.count {
            let order = commands[i] & 7, count = commands[i] >> 3
            i += 1
            guard order == 1 || order == 2, count <= UInt64((commands.count - i) / 2) else { throw Failure.corrupt }
            for _ in 0..<count {
                x &+= signed(commands[i])
                y &+= signed(commands[i + 1])
                i += 2
                let point = Point(x: Double(x), y: Double(y))
                if order == 1 {
                    result.append([point])
                } else {
                    guard !result.isEmpty else { throw Failure.corrupt }
                    result[result.count - 1].append(point)
                }
            }
        }
        return result.filter { $0.count > 1 }
    }

    /// Campos de Protocol Buffers.
    private struct Reader {
        enum Value {
            case number(UInt64)
            case bytes(Data)
        }

        private let data: Data
        private var index: Data.Index

        init(_ data: Data) {
            self.data = data
            index = data.startIndex
        }

        static func numbers(_ data: Data) throws -> [UInt64] {
            var reader = Reader(data), result: [UInt64] = []
            while reader.index < data.endIndex { result.append(try reader.varint()) }
            return result
        }

        mutating func next() throws -> (UInt64, Value)? {
            guard index < data.endIndex else { return nil }
            let key = try varint()
            switch key & 7 {
            case 0: return (key >> 3, .number(try varint()))
            case 1: return (key >> 3, .bytes(try take(8)))
            case 2: return (key >> 3, .bytes(try take(try varint())))
            case 5: return (key >> 3, .bytes(try take(4)))
            default: throw Failure.corrupt
            }
        }

        private mutating func take(_ count: UInt64) throws -> Data {
            guard count <= UInt64(data.endIndex - index) else { throw Failure.corrupt }
            defer { index += Int(count) }
            return data[index..<index + Int(count)]
        }

        private mutating func varint() throws -> UInt64 {
            var result: UInt64 = 0
            for shift in stride(from: UInt64(0), to: 64, by: 7) {
                guard index < data.endIndex else { throw Failure.corrupt }
                let byte = data[index]
                index += 1
                result |= UInt64(byte & 0x7F) << shift
                if byte < 0x80 { return result }
            }
            throw Failure.corrupt
        }
    }
}

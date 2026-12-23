import Foundation
import SceneKit

/// One part of the body as drawn: its name, its tissue colour, its box and its mesh.
final class PartMesh {
    let key: String
    let system: String
    let color: UInt32
    let isSheet: Bool
    let min: SIMD3<Float>
    let max: SIMD3<Float>
    let geometry: SCNGeometry

    var center: SIMD3<Float> { (min + max) / 2 }
    var radius: Float { simd_length(max - min) / 2 }

    init(key: String, system: String, color: UInt32, isSheet: Bool, min: SIMD3<Float>, max: SIMD3<Float>, geometry: SCNGeometry) {
        self.key = key
        self.system = system
        self.color = color
        self.isSheet = isSheet
        self.min = min
        self.max = max
        self.geometry = geometry
    }
}

/// Reads the geometry files tools/export-geometry.mjs writes (the format is described there). Each system is read once
/// and kept: the body, a quiz and the library's previews all draw the same meshes.
final class BodyLibrary {
    static let shared = BodyLibrary(folder: Bundle.main.bundleURL.appendingPathComponent("Models"))

    private struct Header: Decodable {
        struct Entry: Decodable {
            let k: String
            let c: String
            let b: [Float]
            let v: Int
            let n: Int
            let w: Int
            let o: Int
            let e: Int?
        }
        let system: String
        let parts: [Entry]
    }

    private let folder: URL
    private var loaded: [String: [PartMesh]] = [:]
    private let lock = NSLock()

    init(folder: URL) { self.folder = folder }

    /// Blocking: call it off the main thread.
    func meshes(of system: String) -> [PartMesh] {
        lock.lock()
        defer { lock.unlock() }
        if let have = loaded[system] { return have }
        let meshes = (try? read(system)) ?? []
        loaded[system] = meshes
        return meshes
    }

    func isLoaded(_ system: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return loaded[system] != nil
    }

    private func read(_ system: String) throws -> [PartMesh] {
        let data = try Data(contentsOf: folder.appendingPathComponent("\(system).hmn"), options: .mappedIfSafe)
        guard data.count > 8, data.prefix(4) == Data("HMN1".utf8) else { return [] }
        let length = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })
        let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 8 ..< 8 + length))
        let base = 8 + length
        var out = [PartMesh?](repeating: nil, count: header.parts.count)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            out.withUnsafeMutableBufferPointer { slots in
                let slots = UncheckedSlots(slots)
                DispatchQueue.concurrentPerform(iterations: header.parts.count) { i in
                    slots.pointer[i] = Self.mesh(header.parts[i], system: header.system, raw: raw, base: base)
                }
            }
        }
        return out.compactMap { $0 }
    }

    private struct UncheckedSlots: @unchecked Sendable {
        let pointer: UnsafeMutableBufferPointer<PartMesh?>
        init(_ p: UnsafeMutableBufferPointer<PartMesh?>) { pointer = p }
    }

    private static func mesh(_ p: Header.Entry, system: String, raw: UnsafeRawBufferPointer, base: Int) -> PartMesh {
        let lo = SIMD3<Float>(p.b[0], p.b[1], p.b[2])
        let hi = SIMD3<Float>(p.b[3], p.b[4], p.b[5])
        let step = (hi - lo) / 65535
        let positions = base + p.o
        let normals = positions + ((p.v * 6 + 3) & ~3)
        let indices = normals + p.v * 4

        // Interleaved: position then normal, 24 bytes a vertex.
        var vertices = Data(count: p.v * 24)
        vertices.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
            let f = dst.bindMemory(to: Float.self)
            for i in 0 ..< p.v {
                let q = positions + i * 6
                let m = normals + i * 4
                f[i * 6] = lo.x + Float(raw.loadUnaligned(fromByteOffset: q, as: UInt16.self)) * step.x
                f[i * 6 + 1] = lo.y + Float(raw.loadUnaligned(fromByteOffset: q + 2, as: UInt16.self)) * step.y
                f[i * 6 + 2] = lo.z + Float(raw.loadUnaligned(fromByteOffset: q + 4, as: UInt16.self)) * step.z
                f[i * 6 + 3] = Float(raw.load(fromByteOffset: m, as: Int8.self)) / 127
                f[i * 6 + 4] = Float(raw.load(fromByteOffset: m + 1, as: Int8.self)) / 127
                f[i * 6 + 5] = Float(raw.load(fromByteOffset: m + 2, as: Int8.self)) / 127
            }
        }
        let source = { (semantic: SCNGeometrySource.Semantic, offset: Int) in
            SCNGeometrySource(data: vertices, semantic: semantic, vectorCount: p.v, usesFloatComponents: true,
                              componentsPerVector: 3, bytesPerComponent: 4, dataOffset: offset, dataStride: 24)
        }
        let element = SCNGeometryElement(data: Data(raw[indices ..< indices + p.n * p.w]), primitiveType: .triangles,
                                         primitiveCount: p.n / 3, bytesPerIndex: p.w)
        let geometry = SCNGeometry(sources: [source(.vertex, 0), source(.normal, 12)], elements: [element])
        return PartMesh(key: p.k, system: system, color: UInt32(p.c.dropFirst(), radix: 16) ?? 0xB98A7A, isSheet: p.e == 1,
                        min: lo, max: hi, geometry: geometry)
    }
}

import SwiftUI
import UIKit
import ImageIO
import AVFoundation
import UniformTypeIdentifiers
import CoreTransferable

struct MediaSpec: Codable, Hashable {
    var frames: [UUID]
    var fps: Double = 12
    var speed: Double = 1
    var bounce: Bool = false
    var cornerRadius: Double = 0
    var isVideo: Bool = false

    var rate: Double { max(0.1, fps * speed) }
    var duration: Double { Double(frames.count) / rate }

    func index(at t: Double) -> Int {
        let n = frames.count
        guard n > 1, t.isFinite else { return 0 }
        let step = Int64((max(0, t) * rate).rounded(.down))
        if bounce {
            let p = Int(step % Int64(2 * n))
            return p < n ? p : 2 * n - 1 - p
        }
        return Int(step % Int64(n))
    }

    enum CodingKeys: String, CodingKey { case frames, fps, speed, bounce, cornerRadius, isVideo }

    init(frames: [UUID], fps: Double = 12, isVideo: Bool = false) {
        self.frames = frames
        self.fps = fps
        self.isVideo = isVideo
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        frames = try c.decodeIfPresent([UUID].self, forKey: .frames) ?? []
        fps = try c.decodeIfPresent(Double.self, forKey: .fps) ?? 12
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        bounce = try c.decodeIfPresent(Bool.self, forKey: .bounce) ?? false
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 0
        isVideo = try c.decodeIfPresent(Bool.self, forKey: .isVideo) ?? false
    }

    static func size(_ img: UIImage?, k: CGFloat) -> CGSize {
        let aspect = img.map { $0.size.height > 0 ? $0.size.width / $0.size.height : 1 } ?? 1
        let w = 600 * k
        return CGSize(width: w, height: w / max(0.25, min(4, aspect)))
    }

    static func fillScale(_ img: UIImage?, deviceAspect: Double) -> Double {
        let s = size(img, k: 1)
        let screenH = 1000 / max(0.1, deviceAspect)
        return max(1000 / s.width, screenH / s.height) * 1.002
    }
}

nonisolated struct DecodedMedia: @unchecked Sendable {
    var frames: [CGImage]
    var fps: Double
    var isVideo: Bool
    var trimmed: Bool
}

nonisolated enum MediaDecoder {
    static let maxFrames = 60
    static let pixelBudget = 18_000_000.0
    static let maxSide = 820

    private static func budget(_ w: Int, _ h: Int) -> Int {
        let px = Double(max(1, w * h))
        return max(2, min(maxFrames, Int(pixelBudget / px)))
    }

    static func gif(_ data: Data) -> DecodedMedia? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(src)
        guard count > 1 else { return nil }

        var delays: [Double] = []
        for i in 0..<count { delays.append(delay(src, i)) }
        let total = max(0.1, delays.reduce(0, +))

        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        func frame(_ i: Int) -> CGImage? {
            CGImageSourceCreateThumbnailAtIndex(src, i, opts as CFDictionary)
        }
        guard let first = frame(0) else { return nil }
        let cap = budget(first.width, first.height)

        var fps = min(15, max(2, (Double(count) / total).rounded()))
        var n = max(2, Int((total * fps).rounded()))
        var trimmed = false
        if n > cap {
            fps = max(4, Double(cap) / total)
            n = Int((total * fps).rounded())
            if n > cap { n = cap; trimmed = true }
        }

        var starts: [Double] = []
        var acc = 0.0
        for d in delays { starts.append(acc); acc += d }

        var cache: [Int: CGImage] = [0: first]
        var out: [CGImage] = []
        for j in 0..<n {
            let t = (Double(j) + 0.5) / fps
            var idx = count - 1
            for i in 0..<count where t < starts[i] + delays[i] { idx = i; break }
            if let img = cache[idx] ?? frame(idx) {
                cache[idx] = img
                out.append(img)
            }
        }
        guard out.count > 1 else { return nil }
        return DecodedMedia(frames: out, fps: fps, isVideo: false, trimmed: trimmed)
    }

    private static func delay(_ src: CGImageSource, _ i: Int) -> Double {
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any] else { return 0.1 }
        let dicts = [props[kCGImagePropertyGIFDictionary], props[kCGImagePropertyPNGDictionary],
                     props[kCGImagePropertyWebPDictionary]].compactMap { $0 as? [CFString: Any] }
        for d in dicts {
            let keys: [CFString] = [kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime,
                                    kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime,
                                    kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime]
            for k in keys {
                if let v = (d[k] as? NSNumber)?.doubleValue, v > 0.011 { return v }
            }
        }
        return 0.1
    }

    static func video(_ url: URL) async -> DecodedMedia? {
        let asset = AVURLAsset(url: url)
        guard let dur = try? await asset.load(.duration), dur.seconds.isFinite, dur.seconds > 0 else { return nil }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: maxSide, height: maxSide)
        let tol = CMTime(value: 1, timescale: 60)
        gen.requestedTimeToleranceBefore = tol
        gen.requestedTimeToleranceAfter = tol

        guard let first = try? await gen.image(at: .zero).image else { return nil }
        let cap = budget(first.width, first.height)
        let fps = 12.0
        let want = max(2, Int(dur.seconds * fps))
        let n = min(cap, want)

        var out: [CGImage] = [first]
        for j in 1..<n {
            let t = CMTime(seconds: Double(j) / fps, preferredTimescale: 600)
            if let img = try? await gen.image(at: t).image { out.append(img) }
        }
        guard out.count > 1 else { return nil }
        return DecodedMedia(frames: out, fps: fps, isVideo: true, trimmed: want > n)
    }
}

nonisolated struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { got in
            let ext = got.file.pathExtension.isEmpty ? "mov" : got.file.pathExtension
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: got.file, to: dest)
            return PickedMovie(url: dest)
        }
    }
}

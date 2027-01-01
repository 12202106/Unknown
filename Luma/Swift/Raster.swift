import Foundation
import SwiftUI
import CoreGraphics
#if os(iOS)
import UIKit
#endif

struct Proof {
    var image: Image
    var bins: [[Int]]
    var pixels: Data
    var width: Int
    var height: Int

    func sample(at p:CGPoint) -> PixelSample? {
        let x = min(width-1,max(0,Int(p.x*CGFloat(width))))
        let y = min(height-1,max(0,Int(p.y*CGFloat(height))))
        let i = (y*width+x)*4
        let a = Int(pixels[i+3])
        if a == 0 { return nil }
        return PixelSample(r:Int(pixels[i])*255/a,g:Int(pixels[i+1])*255/a,b:Int(pixels[i+2])*255/a)
    }
}

extension Layer {
    var hasPhoto: Bool { kind == .alpine || kind == .summit || kind == .photo }
    var ungraded: Layer {
        var copy = self
        copy.grade = Grade()
        copy.corrections = nil
        copy.retouch = nil
        copy.tone = Tone()
        return copy
    }
}

// Cache only rendered pixels. Presentation transforms, brush strokes and
// visibility remain outside the cache and never invalidate the photo.
@MainActor final class PhotoCache {
    static let shared = PhotoCache()
    struct Entry {
        let id: UUID
        let kind: Layer.Kind
        let source: Data?
        let edge: Int
        let warnings: Bool
        let grade: Grade
        let masks: [Correction]
        let patches: [RepairStroke]
        let proof: Proof
        let cost: Int
    }
    private var entries = [Entry]()
    #if os(iOS)
    // A single scaled source buffer avoids repeatedly decoding a full PNG
    // during a slider gesture. It is never written into an exported layer.
    struct Input {
        let id: UUID
        let source: Data?
        let edge: Int
        let width: Int
        let height: Int
        let pixels: Data
    }
    private var lastSource: Input?
    #else
    private let sample = Data(base64Encoded:Sample.str)
    #endif

    func render(_ layer:Layer, scale:CGFloat, thumbnail:Bool = false, fast:Bool = false, warnings:Bool = false) -> Proof? {
        guard layer.hasPhoto else { return nil }
        #if os(iOS)
        let edge = thumbnail ? 80 : (fast ? 512 : (scale >= 1 ? 8192 : 1152))
        #else
        let edge = thumbnail ? 80 : 160
        #endif
        if let previous = entries.first(where:{
            $0.id == layer.id && $0.kind == layer.kind && $0.edge == edge && $0.warnings == warnings &&
            $0.grade == layer.grade && $0.masks == layer.masks && $0.patches == layer.repairs && $0.source == layer.photo
        }) { return previous.proof }
        #if os(iOS)
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let space = CGColorSpace(name:CGColorSpace.sRGB) else { return nil }
        var data: Data
        let w:Int, h:Int
        if let cached = lastSource, cached.id == layer.id, cached.edge == edge, cached.source == layer.photo {
            w = cached.width
            h = cached.height
            data = cached.pixels
        } else {
            let input:UIImage?
            if layer.kind == .photo { input = layer.photo.flatMap { UIImage(data:$0) } }
            else { input = UIImage(named:layer.kind == .summit ? "Summit" : "Alpine") }
            guard let source = input?.cgImage else { return nil }
            let d = min(1,Double(edge)/Double(max(source.width,source.height)))
            w = max(1,Int(Double(source.width)*d))
            h = max(1,Int(Double(source.height)*d))
            data = Data(count:4*w*h)
            let ok = data.withUnsafeMutableBytes { (raw:UnsafeMutableRawBufferPointer) -> Bool in
                guard let ctx = CGContext(data:raw.baseAddress,width:w,height:h,bitsPerComponent:8,
                    bytesPerRow:w*4,space:space,bitmapInfo:format) else { return false }
                ctx.interpolationQuality = .high
                ctx.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
                return true
            }
            if !ok { return nil }
            if !thumbnail && edge < 8192 {
                lastSource = Input(id:layer.id,source:layer.photo,edge:edge,width:w,height:h,pixels:data)
            }
        }
        #else
        guard layer.kind == .summit, let sample else { return nil }
        let space = CGColorSpaceCreateDeviceRGB()
        let format = CGImageAlphaInfo.premultipliedLast.rawValue
        let step = thumbnail ? 8 : 1
        let w = 128/step, h = 160/step
        var data = sample
        if thumbnail {
            data = Data(count:4*w*h)
            data.withUnsafeMutableBytes { (raw:UnsafeMutableRawBufferPointer) in
                sample.withUnsafeBytes { (source:UnsafeRawBufferPointer) in
                    let out = raw.bindMemory(to:UInt32.self)
                    let src = source.bindMemory(to:UInt32.self)
                    for y in 0..<h { for x in 0..<w { out[y*w+x] = src[(y*128+x)*step] } }
                }
            }
        }
        #endif

        let bins = data.withUnsafeMutableBytes { (raw:UnsafeMutableRawBufferPointer) -> [[Int]] in
            let ptr = raw.bindMemory(to:UInt8.self).baseAddress!
            layer.developPixels(ptr,w,h)
            var hist = [Int](repeating:0,count:192)
            if !thumbnail {
                let strideSize = max(1,Int(sqrt(Double(w*h)/12000)))
                for y in stride(from:0,to:h,by:strideSize) {
                    for x in stride(from:0,to:w,by:strideSize) {
                        let i = 4*(y*w+x)
                        let a = Int(ptr[i+3])
                        if a == 0 { continue }
                        for c in 0..<3 { hist[64*c+min(63,Int(ptr[i+c])*255/a/4)] += 1 }
                    }
                }
            }
            if warnings {
                for k in 0..<(w*h) {
                    let i = 4*k, a = ptr[i+3]
                    if a < 8 { continue }
                    if max(ptr[i],ptr[i+1],ptr[i+2]) >= a-1 {
                        ptr[i] = a; ptr[i+1] = 0; ptr[i+2] = 0
                    } else if max(ptr[i],ptr[i+1],ptr[i+2]) <= 2 {
                        ptr[i] = 0; ptr[i+1] = a/4; ptr[i+2] = a
                    }
                }
            }
            return [Array(hist[0..<64]),Array(hist[64..<128]),Array(hist[128..<192])]
        }
        guard let provider = CGDataProvider(data:data as CFData),
              let output = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*w,
                space:space,bitmapInfo:CGBitmapInfo(rawValue:format),provider:provider,
                decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        let proof = Proof(image:Image(decorative:output,scale:1).resizable(),bins:bins,pixels:data,width:w,height:h)
        let cost = w*h*4
        // Export buffers may be much larger than the interactive cache.
        if cost < 20_000_000 {
            if !thumbnail {
                entries.removeAll { $0.id == layer.id && $0.edge == edge && ($0.grade != Grade() || !$0.masks.isEmpty || !$0.patches.isEmpty) }
            }
            entries.insert(Entry(id:layer.id,kind:layer.kind,source:layer.photo,edge:edge,warnings:warnings,grade:layer.grade,
                masks:layer.masks,patches:layer.repairs,proof:proof,cost:cost),at:0)
            while entries.count>24 || entries.reduce(0,{$0+$1.cost})>32_000_000 { entries.removeLast() }
        }
        return proof
    }
}

extension Layer {
    func developPixels(_ ptr:UnsafeMutablePointer<UInt8>,_ w:Int,_ h:Int) {
        if grade.enabled { grade.opticalSettings?.process(ptr,w,h) }
        self.applyRepairs(ptr,w,h)
        if self.grade.enabled && self.grade != Grade() {
            grade.profileSettings?.process(ptr,w*h)
            self.grade.table.withUnsafeBufferPointer { lut in
                #if os(iOS)
                LumaGrade(ptr,w*h,lut.baseAddress)
                #else
                for i in 0..<(w*h) {
                    let n = 4*i
                    ptr[n] = lut[Int(ptr[n])]
                    ptr[n+1] = lut[256+Int(ptr[n+1])]
                    ptr[n+2] = lut[512+Int(ptr[n+2])]
                }
                #endif
            }
            self.grade.detailSettings?.process(ptr,w,h)
            if let m = self.grade.mixer, m != Mixer() { Developer(m).process(ptr,w,h) }
        }
        for correction in self.masks { correction.apply(ptr,width:w,height:h) }
        if grade.enabled { grade.focusSettings?.process(ptr,w,h) }
    }
}

extension Proof {
    var lumaCounts:[Int] {
        pixels.withUnsafeBytes { (raw:UnsafeRawBufferPointer)->[Int] in
            let p = raw.bindMemory(to:UInt8.self)
            var bins = [Int](repeating:0,count:256)
            let step = max(1,Int(sqrt(Double(width*height)/32768)))
            for y in stride(from:0,to:height,by:step) {
                for x in stride(from:0,to:width,by:step) {
                    let k = 4*(y*width+x), a = Int(p[k+3])
                    if a==0 { continue }
                    let l = 54*Int(p[k])+183*Int(p[k+1])+19*Int(p[k+2])
                    bins[min(255,(l*255/a+128)/256)] += 1
                }
            }
            return bins
        }
    }
}

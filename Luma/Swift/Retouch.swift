import Foundation
import SwiftUI

// Points are in the image's local normalized space so painting survives
// canvas crops, transforms and different preview/export resolutions.
struct RepairStroke: Codable, Equatable {
    var source: CGPoint
    var trail: [CGPoint]
    var radius: Double
    var softness: Double
    var opacity: Double
    var matchTone: Bool

    var valid: Bool {
        (0.001...0.3).contains(radius) && (0...1).contains(softness) && (0...1).contains(opacity) &&
        !trail.isEmpty && trail.count <= 2048 &&
        ([source]+trail).allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }
    }
}

extension Layer {
    var repairs:[RepairStroke] {
        get { retouch ?? [] }
        set { retouch = newValue }
    }

    func applyRepairs(_ data:UnsafeMutablePointer<UInt8>,_ w:Int,_ h:Int) {
        if repairs.isEmpty { return }
        // Snapshot the pre-retouch pixels. A stroke does not resample itself.
        let original = Array(UnsafeBufferPointer(start:data,count:w*h*4))
        func average(_ cx:Int,_ cy:Int,_ radius:Double) -> [Double] {
            var sum = [Double](repeating:0,count:3)
            var alpha = 0.0
            for n in 0..<32 {
                let angle = Double(n) * .pi / 16
                let x = Int(Double(cx)+cos(angle)*radius)
                let y = Int(Double(cy)+sin(angle)*radius)
                if x<0 || x>=w || y<0 || y>=h { continue }
                let index = 4*(y*w+x)
                alpha += Double(original[index+3])
                for c in 0..<3 { sum[c] += Double(original[index+c]) }
            }
            return sum.map { $0/max(1,alpha) }
        }
        for stroke in repairs {
            guard let dest = stroke.trail.first else { continue }
            let r = max(0.7,stroke.radius*Double(w))
            let offsetX = Int(((stroke.source.x-dest.x)*CGFloat(w)).rounded())
            let offsetY = Int(((stroke.source.y-dest.y)*CGFloat(h)).rounded())
            let x0 = Int(dest.x*CGFloat(w)), y0 = Int(dest.y*CGFloat(h))
            var bias = [Double](repeating:0,count:3)
            if stroke.matchTone {
                let a = average(x0,y0,r), b = average(x0+offsetX,y0+offsetY,r)
                for channel in 0..<3 { bias[channel] = a[channel]-b[channel] }
            }
            // Accumulate coverage once per pixel, independent of stamp spacing.
            let minX = max(0,Int((stroke.trail.map(\.x).min() ?? 0)*CGFloat(w))-Int(r)-2)
            let minY = max(0,Int((stroke.trail.map(\.y).min() ?? 0)*CGFloat(h))-Int(r)-2)
            let maxX = min(w,Int((stroke.trail.map(\.x).max() ?? 1)*CGFloat(w))+Int(r)+2)
            let maxY = min(h,Int((stroke.trail.map(\.y).max() ?? 1)*CGFloat(h))+Int(r)+2)
            let stride = maxX-minX
            guard stride>0 && maxY>minY else { continue }
            var coverage = [UInt8](repeating:0,count:stride*(maxY-minY))
            for point in stroke.trail {
                let px = Double(point.x)*Double(w), py = Double(point.y)*Double(h)
                for y in max(minY,Int(py-r))..<min(maxY,Int(py+r)+1) {
                    let dy = (Double(y)+0.5-py)/r
                    for x in max(minX,Int(px-r))..<min(maxX,Int(px+r)+1) {
                        let dx = (Double(x)+0.5-px)/r
                        let t = min(1,max(0,(1-sqrt(dx*dx+dy*dy))/max(0.01,stroke.softness)))
                        let k = (y-minY)*stride+x-minX
                        coverage[k] = max(coverage[k],UInt8(255*t*t*(3-2*t)))
                    }
                }
            }
            for y in minY..<maxY {
                let sy = y+offsetY
                if sy<0 || sy>=h { continue }
                for x in minX..<maxX {
                    let sx = x+offsetX
                    if sx<0 || sx>=w { continue }
                    let t = Double(coverage[(y-minY)*stride+x-minX])/255*stroke.opacity
                    if t == 0 { continue }
                    let i = (y*w+x)*4, j = (sy*w+sx)*4
                    let a = Double(data[i+3]), b = Double(original[j+3])
                    if a == 0 || b == 0 { continue }
                    for c in 0..<3 {
                        let target = a*min(1,max(0,Double(original[j+c])/b+bias[c]))
                        data[i+c] = UInt8(((1-t)*Double(data[i+c])+t*target).rounded())
                    }
                }
            }
        }
    }
}

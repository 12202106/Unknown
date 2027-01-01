import Foundation
import SwiftUI

enum MaskKind: String, Codable, CaseIterable {
    case radial = "径向", linear = "线性", brush = "画笔", range = "亮度", color = "颜色"
}

struct Dab: Codable, Equatable {
    var point: CGPoint
    var radius: CGFloat
    var subtract: Bool
}

struct Correction: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: MaskKind
    var start = CGPoint(x:0.5,y:0.5)
    var end = CGPoint(x:0.75,y:0.72)
    var dabs: [Dab] = []
    var feather = 0.65
    var center = 0.5
    var spread = 0.28
    var exposure = 0.35
    var saturation = 0.0
    var temperature = 0.0
    var pickedRGB: UInt32?
    var visible = true
    var invert = false
    var valid:Bool {
        let points = [start,end]+dabs.map(\.point)
        return points.allSatisfy { abs($0.x)<=4 && abs($0.y)<=4 } &&
            dabs.count<=4096 && dabs.allSatisfy { $0.radius > 0 && $0.radius <= 1 } &&
            [center,spread,feather].allSatisfy { (0...1).contains($0) } &&
            abs(exposure)<=4 && abs(temperature)<=1 && abs(saturation)<=1
    }

    func apply(_ bytes:UnsafeMutablePointer<UInt8>,width:Int,height:Int) {
        guard visible else { return }
        let dx = 1/Double(width), dy = 1/Double(height)
        let u = Double(end.x-start.x), v = Double(end.y-start.y)
        let len = max(0.000001,u*u+v*v)
        let ix = 1/max(0.003,abs(u)), iy = 1/max(0.003,abs(v))
        if kind == .color && pickedRGB == nil { return }
        let rgb = pickedRGB ?? 0
        let sampleR = Double((rgb>>16)&255)/255
        let sampleG = Double((rgb>>8)&255)/255
        let sampleB = Double(rgb&255)/255
        let gain = pow(2,exposure)-1
        let falloff = max(0.01,feather)
        // Accumulate soft brush dabs only within their bounding boxes.
        var paint = [Float]()
        if kind == .brush {
            paint = Array(repeating:0,count:width*height)
            for dab in dabs {
                let cx = Double(dab.point.x)*Double(width)
                let cy = Double(dab.point.y)*Double(height)
                let radius = Double(dab.radius)*Double(width)
                let left = max(0,Int(cx-radius)), right = min(width,Int(cx+radius)+1)
                let top = max(0,Int(cy-radius)), bottom = min(height,Int(cy+radius)+1)
                if left >= right || top >= bottom { continue }
                for y in top..<bottom {
                    for x in left..<right {
                        let a = (Double(x)-cx)/radius, b = (Double(y)-cy)/radius
                        let w = Float(min(1,max(0,(1-sqrt(a*a+b*b))/falloff)))
                        let k = y*width+x
                        paint[k] = dab.subtract ? min(paint[k],1-w) : max(paint[k],w)
                    }
                }
            }
        }
        for y in 0..<height {
            let b = (Double(y)+0.5)*dy-Double(start.y)
            for x in 0..<width {
                let k = y*width+x, i = 4*k
                let alpha = Double(bytes[i+3])
                if alpha == 0 { continue }
                let a = (Double(x)+0.5)*dx-Double(start.x)
                let r = Double(bytes[i]), g = Double(bytes[i+1]), blue = Double(bytes[i+2])
                let luma = r*0.2126+g*0.7152+blue*0.0722
                var t:Double
                switch kind {
                case .radial: t = (1-sqrt(a*a*ix*ix+b*b*iy*iy))/falloff
                case .linear: t = 0.5+(0.5-(a*u+b*v)/len)/falloff
                case .brush: t = Double(paint[k])
                case .color:
                    let dr = r/alpha-sampleR, dg = g/alpha-sampleG, db = blue/alpha-sampleB
                    let distance = sqrt(0.30*dr*dr+0.55*dg*dg+0.15*db*db)
                    t = (1-distance/max(0.005,spread))/falloff
                case .range: t = (1-abs(luma/alpha-center)/max(0.01,spread))/falloff
                }
                t = min(1,max(0,t))
                t = t*t*(3-2*t)
                if invert { t = 1-t }
                if t == 0 { continue }
                let lift = 1+t*gain, s = t*saturation, offset = alpha*temperature*t*0.17
                bytes[i] = UInt8(min(alpha,max(0,((r+(r-luma)*s)*lift+offset).rounded())))
                bytes[i+1] = UInt8(min(alpha,max(0,((g+(g-luma)*s)*lift).rounded())))
                bytes[i+2] = UInt8(min(alpha,max(0,((blue+(blue-luma)*s)*lift-offset).rounded())))
            }
        }
    }
}

extension Layer {
    var masks: [Correction] {
        get { corrections ?? [] }
        set { corrections = newValue }
    }
    func normalized(_ p:CGPoint) -> CGPoint {
        let dx = p.x-bounds.midX, dy = p.y-bounds.midY
        let rad = angle * .pi/180
        let cx = dx*cos(rad)+dy*sin(rad)
        let cy = dy*cos(rad)-dx*sin(rad)
        return CGPoint(x:0.5+(flip ? -cx:cx)/bounds.width,y:0.5+cy/bounds.height)
    }
    func onCanvas(_ p:CGPoint) -> CGPoint {
        let dx = (p.x-0.5)*bounds.width*(flip ? -1:1)
        let dy = (p.y-0.5)*bounds.height
        let rad = angle * .pi/180
        return CGPoint(x:bounds.midX+dx*cos(rad)-dy*sin(rad),y:bounds.midY+dx*sin(rad)+dy*cos(rad))
    }
}

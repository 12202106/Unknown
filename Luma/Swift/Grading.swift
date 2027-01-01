import SwiftUI
import Foundation
#if os(iOS)
import UIKit
#endif

// Piecewise cubic Hermite. Tangents go flat at extrema so edits do not
// introduce overshoot on either side of a turning point.
struct Transfer: Codable, Equatable {
    var knots = [CGPoint(x:0,y:0),CGPoint(x:0.25,y:0.25),CGPoint(x:0.5,y:0.5),
                 CGPoint(x:0.75,y:0.75),CGPoint(x:1,y:1)]

    var valid: Bool {
        guard (2...15).contains(knots.count), knots.first?.x == 0, knots.last?.x == 1 else { return false }
        for (i,p) in knots.enumerated() {
            if !(0...1).contains(p.y) || (i>0 && p.x-knots[i-1].x < 0.009) { return false }
        }
        return true
    }

    func slope(_ i: Int) -> CGFloat {
        let a = knots[i], b = knots[i+1]
        return (b.y-a.y)/max(b.x-a.x,0.0001)
    }
    func tangent(_ i: Int) -> CGFloat {
        if i == 0 { return slope(0) }
        if i == knots.count-1 { return slope(i-1) }
        let a = slope(i-1), b = slope(i)
        return a*b <= 0 ? 0 : 2*a*b/(a+b)
    }
    func map(_ x: CGFloat) -> CGFloat {
        var i = 0
        while i < knots.count-2 && knots[i+1].x < x { i += 1 }
        let a = knots[i], b = knots[i+1]
        let width = b.x-a.x
        let t = min(1,max(0,(x-a.x)/width))
        let u = 1-t
        let p = a.y*u*u*(1+2*t) + b.y*t*t*(1+2*u)
        let q = (tangent(i)*u-tangent(i+1)*t)*u*t*width
        return min(1,max(0,p+q))
    }
}

struct Grade: Codable, Equatable {
    var curves = [Transfer(),Transfer(),Transfer(),Transfer()]
    var exposure = 0.0
    var highlights = 0.0
    var shadows = 0.0
    var whites = 0.0
    var blacks = 0.0
    var warmth = 0.0
    var tint = 0.0
    var enabled = true
    var mixer: Mixer?
    var detailSettings: DetailSettings?
    var opticalSettings: Optics?
    var profileSettings: ColorRendering?
    var focusSettings: FocusBlur?
    var valid: Bool {
        (profileSettings?.valid ?? true) && (focusSettings?.valid ?? true) &&
        (detailSettings?.valid ?? true) && (opticalSettings?.valid ?? true) &&
        (mixer?.valid ?? true) && curves.count == 4 && curves.allSatisfy { $0.valid } && abs(exposure) <= 4 &&
        [highlights,shadows,whites,blacks,warmth,tint].allSatisfy { abs($0) <= 1 }
    }

    func map(_ v: Int, _ channel: Int) -> Int {
        guard enabled else { return v }
        let x = Double(v)/255
        let low = 1-x
        let lift = shadows*x*low*low*2.6 + highlights*low*x*x*2.6
        let endpoints = whites*x*x*x*0.45 + blacks*low*low*low*0.45
        let temperature = channel == 0 ? warmth : (channel == 2 ? -warmth : -tint)
        let balance = (temperature + tint*0.33) * (0.08 + x*0.24)
        let y = min(1,max(0,x*pow(2,exposure)+lift+endpoints+balance))
        let value = curves[channel+1].map(curves[0].map(CGFloat(y)))
        return Int((value*255).rounded())
    }
    func color(_ hex: UInt32) -> Color {
        let r = UInt32(map(Int(hex>>16),0))
        let g = UInt32(map(Int((hex>>8)&255),1))
        let b = UInt32(map(Int(hex&255),2))
        return rgb((r<<16)|(g<<8)|b)
    }
    var table: [UInt8] {
        var bytes = [UInt8]()
        for c in 0..<3 {
            for i in 0..<256 { bytes.append(UInt8(map(i,c))) }
        }
        return bytes
    }
}

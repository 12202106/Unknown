import Foundation
import SwiftUI

enum FilmProfile:String,Codable,CaseIterable {
    case standard = "标准", portrait = "人像", landscape = "风光"
    case neutral = "柔和", vivid = "鲜明", mono = "黑白"
}

struct Primary: Codable, Equatable {
    var shift = 0.0
    var gain = 0.0
}

struct ColorRendering: Codable, Equatable {
    var profile = FilmProfile.standard
    var amount = 1.0
    var primaries = Array(repeating:Primary(),count:3)
    var shadowTint = 0.0

    var valid: Bool {
        (0...1).contains(amount) && abs(shadowTint)<=1 && primaries.count==3 &&
        primaries.allSatisfy { abs($0.shift)<=1 && abs($0.gain)<=1 }
    }

    // A three-column colour matrix. Subtract the neutral component so
    // moving a primary never colours a grey card.
    func process(_ p:UnsafeMutablePointer<UInt8>,_ count:Int) {
        let r = primaries[0], g = primaries[1], b = primaries[2]
        let chroma = (r != Primary() || g != Primary() || b != Primary())
        if !chroma && shadowTint==0 && (profile == .standard || amount == 0) { return }
        for k in 0..<count {
            let i = 4*k, a = Double(p[i+3])
            if a == 0 { continue }
            let rr = Double(p[i])/a, gg = Double(p[i+1])/a, bb = Double(p[i+2])/a
            let l = 0.2126*rr+0.7152*gg+0.0722*bb
            let x = (rr-l)*0.48, y = (gg-l)*0.48, z = (bb-l)*0.48
            let tint = shadowTint*0.09*(1-l)*(1-l)
            var red = rr+x*r.gain+0.5*(z*b.shift-y*g.shift)+tint*0.5
            var green = gg+y*g.gain+0.5*(x*r.shift-z*b.shift)-tint
            var blue = bb+z*b.gain+0.5*(y*g.shift-x*r.shift)+tint*0.5
            let contrast = l*(1-l)*(2*l-1)
            let strength = l*(1-l)
            switch profile {
            case .standard: break
            case .neutral:
                red -= amount*(contrast*0.5+x*0.35)
                green -= amount*(contrast*0.5+y*0.35)
                blue -= amount*(contrast*0.5+z*0.35)
            case .portrait:
                red += amount*(0.16*strength-0.28*contrast)
                green += amount*(0.07*strength-0.27*contrast)
                blue -= amount*(0.04*strength+0.20*contrast)
            case .landscape:
                red += amount*(0.5*contrast+0.3*x-0.09*strength)
                green += amount*(0.5*contrast+0.4*y+0.04*strength)
                blue += amount*(0.5*contrast+0.6*z+0.08*strength)
            case .vivid:
                red += amount*(0.78*contrast+0.6*x)
                green += amount*(0.78*contrast+0.6*y)
                blue += amount*(0.78*contrast+0.6*z)
            case .mono:
                let v = 0.34*red+0.53*green+0.13*blue+0.52*contrast
                red += amount*(v-red); green += amount*(v-green); blue += amount*(v-blue)
            }
            p[i] = UInt8((a*min(1,max(0,red))).rounded())
            p[i+1] = UInt8((a*min(1,max(0,green))).rounded())
            p[i+2] = UInt8((a*min(1,max(0,blue))).rounded())
        }
    }
}

struct FocusBlur: Codable, Equatable {
    var center = CGPoint(x:0.5,y:0.5)
    var amount = 0.0
    var size = 0.22
    var feather = 0.38
    var linear = false
    var valid:Bool {
        (0...1).contains(center.x) && (0...1).contains(center.y) &&
        [amount,size,feather].allSatisfy { (0...1).contains($0) }
    }

    // Two separable box passes per channel. Blend in premultiplied space
    // and keep only a single channel of temporary pixels at a time.
    func process(_ p:UnsafeMutablePointer<UInt8>, _ w:Int,_ h:Int) {
        guard amount>0 else { return }
        let radius = max(1,Int(Double(max(w,h))*0.022*amount))
        var weights = [UInt8](repeating:0,count:w*h)
        var plane = weights, scratch = weights
        let inv = 1/Double(min(w,h))
        for y in 0..<h {
            let dy = (Double(y)+0.5-Double(center.y)*Double(h))*inv
            for x in 0..<w {
                let dx = (Double(x)+0.5-Double(center.x)*Double(w))*inv
                let distance = linear ? abs(dy) : sqrt(dx*dx+dy*dy)
                let t = min(1,max(0,(distance-size*0.68)/max(0.005,feather*0.7)))
                weights[y*w+x] = UInt8((255*t*t*(3-2*t)*min(1,amount*3)).rounded())
            }
        }
        func pass(_ input:[UInt8], _ output:inout [UInt8],_ length:Int,_ count:Int,_ delta:Int,_ next:Int) {
            for line in 0..<count {
                let start = line*next
                var sum = 0
                for i in 0..<min(length,radius) { sum += Int(input[start+i*delta]) }
                for j in 0..<length {
                    if j+radius<length { sum += Int(input[start+(j+radius)*delta]) }
                    if j>radius { sum -= Int(input[start+(j-radius-1)*delta]) }
                    let n = min(length,j+radius+1)-max(0,j-radius)
                    output[start+j*delta] = UInt8((sum+n/2)/n)
                }
            }
        }
        for c in 0..<4 {
            for i in 0..<w*h { plane[i] = p[4*i+c] }
            for _ in 0..<2 {
                pass(plane,&scratch,w,h,1,w)
                pass(scratch,&plane,h,w,w,1)
            }
            for i in 0..<w*h {
                let t = Int(weights[i])
                let value = Int(p[4*i+c])*(255-t)+Int(plane[i])*t
                p[4*i+c] = UInt8((value+127)/255)
            }
        }
    }
}

extension Grade {
    var rendering:ColorRendering {
        get { profileSettings ?? ColorRendering() }
        set { profileSettings = newValue }
    }
    var focus:FocusBlur {
        get { focusSettings ?? FocusBlur() }
        set { focusSettings = newValue }
    }
}

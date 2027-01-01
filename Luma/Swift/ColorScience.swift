import Foundation
import SwiftUI

struct Band: Codable, Equatable {
    var hue = 0.0
    var saturation = 0.0
    var luminance = 0.0
    var valid: Bool { abs(hue) <= 1 && abs(saturation) <= 1 && abs(luminance) <= 1 }
}

struct Mixer: Codable, Equatable {
    // Red, orange, yellow, green, aqua, blue, violet and magenta.
    static let centers: [Double] = [0,30,60,120,180,228,270,315,360]
    static let chips: [UInt32] = [0xf45154,0xff953d,0xf6d648,0x77cc5e,0x3acbc3,0x4d84fd,0x9166ef,0xe657be]
    static let names = ["红","橙","黄","绿","青","蓝","紫","洋红"]
    var bands = Array(repeating:Band(),count:8)
    var wheels = Array(repeating:CGPoint.zero,count:3)
    var vibrance = 0.0
    var saturation = 0.0
    var contrast = 0.0
    var fade = 0.0
    var vignette = 0.0
    var grain = 0.0
    var valid: Bool {
        bands.count == 8 && bands.allSatisfy(\.valid) &&
        wheels.count == 3 && wheels.allSatisfy { abs($0.x)<=1 && abs($0.y)<=1 } &&
        [vibrance,saturation,contrast,fade,vignette,grain].allSatisfy { abs($0)<=1 }
    }

    // Smoothly interpolate controls on the hue circle including magenta to red.
    func interpolate(_ degree: Double) -> Band {
        var n = 0
        while n<7 && degree > Self.centers[n+1] { n += 1 }
        let span = Self.centers[n+1] - Self.centers[n]
        let x = (degree-Self.centers[n])/span
        let t = x*x*(3-2*x)
        let a = bands[n], b = bands[(n+1)%8]
        return Band(hue:a.hue*(1-t)+b.hue*t,
                    saturation:a.saturation*(1-t)+b.saturation*t,
                    luminance:a.luminance*(1-t)+b.luminance*t)
    }
}

struct Look: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var grade: Grade
    static let builtins: [Look] = {
        var film = Grade()
        film.warmth = 0.19
        film.highlights = -0.22
        film.shadows = 0.13
        film.mix.fade = 0.25
        film.mix.vibrance = 0.24
        film.mix.wheels[0] = CGPoint(x:-0.34,y:0.35)
        film.mix.wheels[2] = CGPoint(x:0.56,y:-0.36)
        var ice = Grade()
        ice.warmth = -0.34
        ice.mix.contrast = 0.22
        ice.mix.bands[5] = Band(hue:-0.48,saturation:0.4,luminance:-0.15)
        ice.mix.bands[1].saturation = -0.42
        var dark = Grade()
        dark.exposure = -0.34
        dark.mix.vignette = -0.6
        dark.mix.bands[1].saturation = 0.65
        dark.mix.contrast = 0.18
        dark.mix.saturation = -0.34
        dark.mix.wheels[1] = CGPoint(x:-0.38,y:0.22)
        var mono = Grade()
        mono.mix.saturation = -1
        mono.mix.contrast = 0.33
        mono.mix.grain = 0.17
        var rose = Grade()
        rose.warmth = 0.28
        rose.tint = 0.34
        rose.shadows = 0.17
        rose.mix.wheels[0] = CGPoint(x:0.23,y:0.48)
        rose.mix.fade = 0.22
        return [Look(id:"base",name:"原片",grade:Grade()),Look(id:"film",name:"暖调胶片",grade:film),
                Look(id:"ice",name:"冰川蓝",grade:ice),Look(id:"dark",name:"暮色",grade:dark),
                Look(id:"mono",name:"银盐",grade:mono),Look(id:"rose",name:"蔷薇",grade:rose)]
    }()
}

// Built-in looks specify only the controls they change. While auditioning
// them, always mix from the same grade so switching looks never stacks them.
struct LookAdjustment {
    let layerID: UUID
    let source: Grade
    let look: Look
    var amount: Double = 1

    func matches(_ layer: Layer) -> Bool {
        layer.id == layerID && layer.grade == result
    }

    var result: Grade {
        let t = min(1,max(0,amount))
        guard t > 0 else { return source }
        let target = look.grade
        func blend(_ a: Double, _ b: Double) -> Double {
            b == 0 ? a : a * (1-t) + b * t
        }
        var value = source
        value.exposure = blend(source.exposure,target.exposure)
        value.highlights = blend(source.highlights,target.highlights)
        value.shadows = blend(source.shadows,target.shadows)
        value.warmth = blend(source.warmth,target.warmth)
        value.tint = blend(source.tint,target.tint)
        var mix = source.mix
        let recipe = target.mix
        mix.vibrance = blend(mix.vibrance,recipe.vibrance)
        mix.saturation = blend(mix.saturation,recipe.saturation)
        mix.contrast = blend(mix.contrast,recipe.contrast)
        mix.fade = blend(mix.fade,recipe.fade)
        mix.vignette = blend(mix.vignette,recipe.vignette)
        mix.grain = blend(mix.grain,recipe.grain)
        for i in mix.bands.indices {
            let a = mix.bands[i], b = recipe.bands[i]
            mix.bands[i] = Band(hue:blend(a.hue,b.hue),saturation:blend(a.saturation,b.saturation),
                                luminance:blend(a.luminance,b.luminance))
        }
        for i in mix.wheels.indices where recipe.wheels[i] != .zero {
            let a = mix.wheels[i], b = recipe.wheels[i]
            mix.wheels[i] = CGPoint(x:a.x*(1-t)+b.x*t,y:a.y*(1-t)+b.y*t)
        }
        value.mix = mix
        return value
    }
}

extension Grade {
    var mix: Mixer {
        get { mixer ?? Mixer() }
        set { mixer = newValue }
    }
}


struct TintVector {
    var r: Double, g: Double, b: Double
    init(_ p: CGPoint) {
        r = p.x * 0.18
        g = (-0.5*p.x - 0.866*p.y) * 0.18
        b = (-0.5*p.x + 0.866*p.y) * 0.18
    }
}

struct Developer {
    let mix: Mixer
    let hues: [Band]
    let shadows: TintVector
    let mids: TintVector
    let highs: TintVector

    init(_ m:Mixer) {
        mix = m
        hues = (0...360).map { m.interpolate(Double($0)) }
        shadows = TintVector(m.wheels[0])
        mids = TintVector(m.wheels[1])
        highs = TintVector(m.wheels[2])
    }

    @inline(__always)
    func process(_ pixels:UnsafeMutablePointer<UInt8>, _ width:Int,_ height:Int) {
        let dx = 2.0/Double(width), dy = 2.0/Double(height)
        var random:UInt32 = 345
        for y in 0..<height {
            let yy = Double(y)*dy-1
            for x in 0..<width {
                let i = 4*(x+y*width)
                let alpha = Double(pixels[i+3])
                if alpha == 0 { continue }
                let r = Double(pixels[i])/alpha
                let g = Double(pixels[i+1])/alpha
                let b = Double(pixels[i+2])/alpha
                let maximum = max(r,g,b), minimum = min(r,g,b)
                let chroma = maximum-minimum
                var l = 0.5*(maximum+minimum)
                var hue = 0.0
                if chroma>0 {
                    if maximum == r { hue = (g-b)/chroma }
                    else if maximum == g { hue = (b-r)/chroma+2 }
                    else { hue = (r-g)/chroma+4 }
                    if hue<0 { hue += 6 }
                }
                let band = hues[Int((hue*60).rounded())]
                let sat = chroma/max(0.000001,1-abs(2*l-1))
                let strength = 1+mix.vibrance*(1-sat)
                let s = min(1,max(0,sat*strength*(1+mix.saturation)*(1+band.saturation)))
                let h = hue+band.hue*0.6
                let hue6 = h<0 ? h+6 : (h>=6 ? h-6 : h)
                l += band.luminance*min(1,sat*4)*l*(1-l)
                l = min(1,max(0,0.5+(l-0.5)*(1+mix.contrast)))
                let c = s*(1-abs(2*l-1))
                let m = l-0.5*c
                let v = c*(1-abs(hue6-2*floor(hue6/2)-1))
                var rr = m, gg = m, bb = m
                switch Int(hue6) {
                case 0: rr += c; gg += v
                case 1: rr += v; gg += c
                case 2: gg += c; bb += v
                case 3: gg += v; bb += c
                case 4: rr += v; bb += c
                default: rr += c; bb += v
                }
                let xx = Double(x)*dx-1
                let d = min(1,0.65*(xx*xx+yy*yy))
                random = 1664525 &* random &+ 1013904223
                let grain = (Double(random>>24)/255-0.5)*mix.grain*0.28
                let bias = mix.fade*0.22*(1-1.35*l)+grain+mix.vignette*d*d*(mix.vignette>0 ? (1-l):l)
                let a = (1-l)*(1-l), z = l*l, mid = 2*l*(1-l)
                let red = rr+bias+a*shadows.r+mid*mids.r+z*highs.r
                let green = gg+bias+a*shadows.g+mid*mids.g+z*highs.g
                let blue = bb+bias+a*shadows.b+mid*mids.b+z*highs.b
                pixels[i] = UInt8((alpha*min(1,max(0,red))).rounded())
                pixels[i+1] = UInt8((alpha*min(1,max(0,green))).rounded())
                pixels[i+2] = UInt8((alpha*min(1,max(0,blue))).rounded())
            }
        }
    }
}

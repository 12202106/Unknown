import Foundation
import SwiftUI

struct DetailSettings: Codable, Equatable {
    var texture = 0.0
    var clarity = 0.0
    var dehaze = 0.0
    var sharpen = 0.0
    var radius = 0.32
    var masking = 0.25
    var noise = 0.0
    var chroma = 0.0

    var valid:Bool {
        [texture,clarity,dehaze].allSatisfy { abs($0)<=1 } &&
        [sharpen,radius,masking,noise,chroma].allSatisfy { (0...1).contains($0) }
    }

    // A summed-area table gives constant-time neighbourhood means at three
    // spatial scales. Luminance detail and colour noise are treated separately.
    func process(_ p:UnsafeMutablePointer<UInt8>,_ w:Int,_ h:Int) {
        guard texture != 0 || clarity != 0 || dehaze != 0 || sharpen != 0 || noise != 0 || chroma != 0 else { return }
        let stride = w+1
        var sums = [UInt32](repeating:0,count:stride*(h+1))
        let chromaSource = chroma>0 ? Array(UnsafeBufferPointer(start:p,count:w*h*4)) : []
        for y in 0..<h {
            var row:UInt32 = 0
            for x in 0..<w {
                let i = (y*w+x)*4, a = Int(p[i+3])
                let v = Int(p[i])*54+Int(p[i+1])*183+Int(p[i+2])*19
                if a>0 { row &+= UInt32((v*255/a+128)/256) }
                let n = y*stride+x+1
                sums[n+stride] = sums[n] &+ row
            }
        }
        func mean(_ x:Int,_ y:Int,_ r:Int)->Double {
            let x0 = max(0,x-r), x1 = min(w,x+1+r)
            let y0 = max(0,y-r), y1 = min(h,y+1+r)
            let top = sums[y0*stride+x1] &- sums[y0*stride+x0]
            let bottom = sums[y1*stride+x1] &- sums[y1*stride+x0]
            return Double(bottom &- top)/Double((x1-x0)*(y1-y0))
        }
        let edge = max(w,h)
        let fine = max(1,Int((0.5+radius*3.0)*max(1,Double(edge)/1800)))
        let middle = max(2,edge/300)
        let broad = max(6,edge/28)
        for y in 0..<h {
            for x in 0..<w {
                let i = 4*(y*w+x)
                let alpha = Double(p[i+3])
                if alpha==0 { continue }
                let r = Double(p[i])*255/alpha, g = Double(p[i+1])*255/alpha, b = Double(p[i+2])*255/alpha
                let l = (54*r+183*g+19*b)/256
                let small = mean(x,y,fine), high = l-small
                let medium = mean(x,y,middle)
                let low = mean(x,y,broad)
                let protect = min(1,max(0,(abs(high)-masking*18+2)/4))
                let smoothing = noise*max(0,1-abs(high)/(15+noise*40))
                let usm = high*(sharpen*1.65*protect*(1-smoothing)-smoothing)
                let local = texture*(l-medium)*0.85+clarity*(medium-low)*1.25
                let midWeight = min(1,max(0,l*(255-l)/6500))
                let haze = dehaze*(0.25+0.6*low/255)
                let lum = l+usm+midWeight*(local+haze*(l-165))
                var red = r-l, blue = b-l
                if chroma>0 {
                    var dr = 0.0, db = 0.0, total = 0.0
                    for yy in max(0,y-1)...min(h-1,y+1) {
                        for xx in max(0,x-1)...min(w-1,x+1) {
                            let j = (yy*w+xx)*4, a = Double(chromaSource[j+3])
                            if a==0 { continue }
                            let rr = Double(chromaSource[j])*255/a
                            let gg = Double(chromaSource[j+1])*255/a
                            let bb = Double(chromaSource[j+2])*255/a
                            let base = (54*rr+183*gg+19*bb)/256
                            let weight = max(0,1-abs(base-l)/42)
                            dr += (rr-base)*weight
                            db += (bb-base)*weight
                            total += weight
                        }
                    }
                    red += chroma*(dr/max(0.001,total)-red)
                    blue += chroma*(db/max(0.001,total)-blue)
                }
                let green = -(54*red+19*blue)/183
                let boost = 1+haze*0.6
                func output(_ delta:Double)->UInt8 {
                    UInt8(min(alpha,max(0,((lum+delta*boost)*alpha/255).rounded())))
                }
                p[i] = output(red); p[i+1] = output(green); p[i+2] = output(blue)
            }
        }
    }
}

struct Optics: Codable, Equatable {
    var barrel = 0.0
    var vertical = 0.0
    var horizontal = 0.0
    var angle = 0.0
    var scale = 0.0
    var constrain = true
    var valid:Bool { [barrel,vertical,horizontal,angle,scale].allSatisfy { abs($0)<=1 } }

    // Inverse-map each pixel once. Normalize the rotation by the true aspect.
    func process(_ p:UnsafeMutablePointer<UInt8>,_ w:Int,_ h:Int) {
        if barrel==0 && vertical==0 && horizontal==0 && angle==0 && scale==0 { return }
        let source = Array(UnsafeBufferPointer(start:p,count:4*w*h))
        let aspect = Double(w)/Double(h), t = angle * Double.pi/12
        let sine = sin(t), cosine = cos(t)
        func map(_ x:Double,_ y:Double,_ zoom:Double)->(Double,Double) {
            let a = (x*cosine+y*sine/aspect)/zoom
            let b = (y*cosine-x*sine*aspect)/zoom
            let s = 1/max(0.12,1+0.26*(a*horizontal+b*vertical))
            let d = (aspect*aspect*a*a+b*b)/(1+aspect*aspect)
            let k = s*(1+0.29*barrel*min(1.3,d))
            return (a*k,b*k)
        }
        var zoom = 1+0.7*scale
        if constrain {
            var low = 0.3, high = 2+max(aspect,1/aspect)
            for _ in 0..<16 {
                let m = (high+low)/2
                var fits = true
                for j in 0...32 {
                    let a = Double(j)/16-1
                    for (x,y) in [(a,-1.0),(a,1.0),(-1.0,a),(1.0,a)] {
                        let q = map(x,y,m)
                        if max(abs(q.0),abs(q.1))>1 { fits = false; break }
                    }
                    if !fits { break }
                }
                if fits { high = m } else { low = m }
            }
            zoom = max(zoom,high)
        }
        let dx = Double(max(1,w-1)), dy = Double(max(1,h-1))
        for y in 0..<h {
            for x in 0..<w {
                let q = map(2*Double(x)/dx-1,2*Double(y)/dy-1,zoom)
                let i = (y*w+x)*4
                if !constrain && max(abs(q.0),abs(q.1))>1.000001 {
                    for c in 0..<4 { p[i+c] = 0 }
                    continue
                }
                let u = min(Double(w-1),max(0,(q.0+1)*0.5*dx))
                let v = min(Double(h-1),max(0,(q.1+1)*0.5*dy))
                let a = Int(u), b = Int(v), c = min(w-1,a+1), d = min(h-1,b+1)
                let tx = u-Double(a), ty = v-Double(b)
                for n in 0..<4 {
                    let top = Double(source[(b*w+a)*4+n])*(1-tx)+Double(source[(b*w+c)*4+n])*tx
                    let bot = Double(source[(d*w+a)*4+n])*(1-tx)+Double(source[(d*w+c)*4+n])*tx
                    p[i+n] = UInt8(min(255,max(0,(top*(1-ty)+bot*ty).rounded())))
                }
            }
        }
    }
}

extension Grade {
    var detail:DetailSettings {
        get { detailSettings ?? DetailSettings() }
        set { detailSettings = newValue }
    }
    var lens:Optics {
        get { opticalSettings ?? Optics() }
        set { opticalSettings = newValue }
    }

    mutating func autoLight(_ counts:[Int]) {
        guard counts.count == 256 else { return }
        let total = counts.reduce(0,+)
        if total==0 { return }
        func percentile(_ fraction:Double)->Double {
            var sum = 0
            for n in 0..<256 {
                sum += counts[n]
                if Double(sum)>=fraction*Double(total) { return Double(n)/255 }
            }
            return 1
        }
        let dark = percentile(0.015), mid = percentile(0.5), bright = percentile(0.985)
        let target = log2(0.44/max(0.01,mid))
        let ceiling = log2(0.965/max(0.01,bright))
        exposure = min(1.8,max(-1.8,min(target,ceiling+0.16)))
        let factor = pow(2,exposure)
        highlights = max(-0.85,min(0.2,(0.89-bright*factor)*1.45))
        whites = min(0.4,max(-0.88,(0.985-max(0.90,bright)*factor)/0.45))
        blacks = max(-0.45,min(0.12,(0.035-dark*factor)*1.25))
        // Solve at the median after accounting for the other tone controls.
        // Otherwise recovering a bright sky can also darken the foreground.
        let u = 1-mid
        let endpoints = (whites*mid*mid*mid+blacks*u*u*u)*0.45
        let residual = 0.42-(mid*factor+endpoints+highlights*u*mid*mid*2.6)
        shadows = max(-0.35,min(0.82,residual/max(0.16,mid*u*u*2.6)))
        mix.contrast = min(0.22,max(-0.12,(0.74-bright+dark)*0.38))
    }
}

import SwiftUI
import Foundation

struct PixelSample {
    let r:Int
    let g:Int
    let b:Int

    var color:Color { rgb(UInt32((r<<16)|(g<<8)|b)) }
    var channel:Int? {
        let upper = max(r,g,b), lower = min(r,g,b)
        if upper-lower < 3 { return nil }
        let range = Double(upper-lower)
        var h:Double
        if upper == r { h = Double(g-b)/range }
        else if upper == g { h = 2+Double(b-r)/range }
        else { h = 4+Double(r-g)/range }
        if h<0 { h += 6 }
        var closest = 0
        for i in 1...8 {
            if abs(h*60-Mixer.centers[i]) < abs(h*60-Mixer.centers[closest]) { closest = i }
        }
        return closest%8
    }

    // The relative temperature/tint model is channel dependent. Solve the
    // two red-green and blue-green balance equations before tone curves.
    func balance(_ grade:inout Grade) {
        func base(_ n:Int)->Double {
            let x = Double(n)/255, y = 1-x
            let tone = grade.shadows*x*y*y*2.6 + grade.highlights*y*x*x*2.6
            return x*pow(2,grade.exposure)+tone+0.45*(grade.whites*x*x*x+grade.blacks*y*y*y)
        }
        let a = 0.08+0.24*Double(r)/255
        let bGain = 0.08+0.24*Double(b)/255
        let gGain = 0.08+0.24*Double(g)/255
        let p = 0.33*a+0.67*gGain, q = 0.33*bGain+0.67*gGain
        let x = base(g)-base(r), y = base(g)-base(b)
        let det = a*q+bGain*p
        grade.warmth = min(1,max(-1,(x*q-p*y)/det))
        grade.tint = min(1,max(-1,(x*bGain+a*y)/det))
    }
}

extension Studio {
    var dropperControl: some View {
        HStack(spacing:6) {
            Button {
                compare = false
                clipWarning = false
                eyedropper.toggle()
            } label: {
                HStack(spacing:5) {
                    Image(systemName:"scope")
                    Text(eyedropper ? "取消取样" : (section == .color ? "白平衡吸管" : "照片选色"))
                }.foregroundStyle(eyedropper ? studioTint : .white)
            }.buttonStyle(.plain)
            Spacer()
            if eyedropper {
                Text(section == .color ? "点取中性灰" : "点取照片颜色").foregroundStyle(studioTint)
            } else if let s = sampled {
                Circle().fill(s.color).frame(width:15,height:15)
                Text("\(s.r)  \(s.g)  \(s.b)").monospacedDigit()
            }
        }.frame(height:34).font(.system(size:13,weight:.medium))
    }

    func readColor(_ canvasPoint:CGPoint) {
        let layer = model.doc.active
        let p = layer.normalized(canvasPoint)
        guard layer.editable, model.doc.frame.contains(canvasPoint),
              (0...1).contains(p.x), (0...1).contains(p.y) else { return }
        var pickLayer = layer.ungraded
        pickLayer.grade.opticalSettings = layer.grade.opticalSettings
        if section == .local, let i = localIndex {
            pickLayer = layer
            pickLayer.masks = Array(layer.masks.prefix(i))
        }
        guard let s = PhotoCache.shared.render(pickLayer,scale:0.5)?.sample(at:p) else {
            model.notice = "请在摄影样片或照片图层的非透明区域取样"
            return
        }
        sampled = s
        eyedropper = false
        if section == .local,let i = localIndex,layer.masks[i].kind == .color {
            model.checkpoint("颜色范围取样")
            model.doc.active.masks[i].pickedRGB = UInt32(s.r<<16 | s.g<<8 | s.b)
        } else if section == .mixer {
            if let channel = s.channel { currentBand = channel }
            else { model.notice = "这个区域接近灰色，请选择颜色更明显的位置" }
        } else if section == .color {
            model.checkpoint("白平衡取样")
            s.balance(&model.doc.active.grade)
        }
    }
}

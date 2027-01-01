import SwiftUI
import Foundation

extension Studio {
    var localIndex:Int? {
        if model.doc.active.masks.isEmpty { return nil }
        return min(maskIndex,model.doc.active.masks.count-1)
    }

    func createCorrection(_ kind:MaskKind) {
        guard model.doc.active.masks.count<8 else { model.notice = "每个照片层最多支持 8 个局部调整"; return }
        model.checkpoint("新建"+kind.rawValue+"蒙版")
        var c = Correction(kind:kind)
        if kind == .linear { c.start = CGPoint(x:0.5,y:0.16); c.end = CGPoint(x:0.5,y:0.66) }
        if kind == .brush { c.exposure = 0.7 }
        eyedropper = kind == .color
        if kind == .color { c.spread = 0.14; clipWarning = false }
        model.doc.active.masks.append(c)
        maskIndex = model.doc.active.masks.count-1
        showOverlay = true
        subtract = false
        compare = false
    }

    func movePin(start:CGPoint,current:CGPoint) {
        guard let i = localIndex, model.doc.active.masks[i].visible else { return }
        var c = model.doc.active.masks[i]
        guard c.kind != .range && c.kind != .color else { return }
        let p = model.doc.active.normalized(current)
        guard p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1 else { return }
        if !maskDrag {
            model.checkpoint(c.kind.rawValue+"蒙版")
            maskDrag = true
            let q = model.doc.active.normalized(start)
            if c.kind != .brush {
                movingOrigin = hypot(q.x-c.start.x,q.y-c.start.y) < 0.055
                movingEnd = hypot(q.x-c.end.x,q.y-c.end.y) < 0.055
                if !movingOrigin && !movingEnd { c.start = p }
            } else { previousDab = nil }
        }
        if c.kind == .brush {
            let radius = CGFloat(brushRadius)
            let previous = previousDab ?? p
            let count = min(120,1+Int(hypot(p.x-previous.x,p.y-previous.y)/max(0.006,radius*0.4)))
            for step in 1...count where c.dabs.count < 4096 {
                let t = CGFloat(step)/CGFloat(count)
                let sample = CGPoint(x:previous.x+(p.x-previous.x)*t,y:previous.y+(p.y-previous.y)*t)
                c.dabs.append(Dab(point:sample,radius:radius,subtract:subtract))
            }
            previousDab = p
        } else if movingOrigin {
            c.end.x += p.x-c.start.x
            c.end.y += p.y-c.start.y
            c.start = p
        } else { c.end = p }
        model.doc.active.masks[i] = c
    }

    func correctionSlider(_ name:String,_ key:WritableKeyPath<Correction,Double>,_ i:Int,
                          range:ClosedRange<Double> = -1...1) -> some View {
        FineSlider(label:name,value:model.doc.active.masks[i][keyPath:key],range:range,changed:{ value in
            guard model.doc.active.masks.indices.contains(i) else { return }
            editStart("局部"+name)
            model.doc.active.masks[i][keyPath:key] = value
        },ended:editEnd)
    }

    var localTools:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:4) {
                ForEach(MaskKind.allCases,id:\.self) { kind in
                    Button { createCorrection(kind) } label: {
                        Text("+ "+kind.rawValue).font(.system(size:12,weight:.medium))
                            .frame(maxWidth:.infinity).frame(height:36)
                            .background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain)
                }
            }
            if let i = localIndex {
                let c = model.doc.active.masks[i]
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(Array(model.doc.active.masks.enumerated()),id:\.offset) { n,mask in
                            Button("\(n+1)  \(mask.kind.rawValue)") { maskIndex = n; eyedropper = false }
                                .foregroundStyle(n == i ? violet : .white).font(.subheadline)
                                .padding(6).background(n == i ? violet.opacity(0.12) : Color.clear,in:Capsule())
                        }
                    }
                }
                HStack(spacing:8) {
                    Button(c.invert ? "取消反转" : "反转") {
                        model.checkpoint("反转局部蒙版")
                        model.doc.active.masks[i].invert.toggle()
                    }
                    Button(showOverlay ? "隐藏控制点" : "显示控制点") { showOverlay.toggle() }
                    Spacer()
                    icon(c.visible ? "eye" : "eye.slash","切换局部调整") {
                        model.checkpoint("局部显隐")
                        model.doc.active.masks[i].visible.toggle()
                    }
                    icon("trash","删除调整") {
                        model.checkpoint("移除局部调整")
                        model.doc.active.masks.remove(at:i)
                        maskIndex = max(0,i-1)
                        eyedropper = false
                    }
                }.font(.caption)
                if c.kind == .brush {
                    Button(subtract ? "当前减去 · 切换为添加" : "当前添加 · 切换为减去") { subtract.toggle() }.font(.caption)
                    FineSlider(label:"笔刷半径 %",value:brushRadius,range:0.01...0.22,
                               changed:{ brushRadius = $0 },ended:{})
                } else if c.kind == .color {
                    HStack {
                        if let hex = c.pickedRGB {
                            Circle().fill(rgb(hex)).frame(width:23,height:23).overlay(Circle().stroke(.white))
                        }
                        Button(eyedropper ? "请在照片上点取颜色" : "重新选择颜色") {
                            compare = false; eyedropper = true
                        }
                    }.font(.subheadline)
                    correctionSlider("颜色范围",\.spread,i,range:0.01...1)
                } else if c.kind == .range {
                    correctionSlider("亮度中心",\.center,i,range:0...1)
                    correctionSlider("选取宽度",\.spread,i,range:0.01...1)
                } else {
                    Text("拖动中心平移，拖动边缘改变范围").font(.caption).opacity(0.65)
                }
                correctionSlider("羽化",\.feather,i,range:0...1)
                correctionSlider("局部曝光",\.exposure,i,range:-4...4)
                correctionSlider("色温",\.temperature,i)
                correctionSlider("饱和度",\.saturation,i)
            } else {
                Text("选择一种蒙版，然后在照片上拖动。").font(.caption).opacity(0.65)
            }
        }
    }

    @ViewBuilder func stageOverlay(scale:CGFloat,size:CGSize) -> some View {
        if compare && developing {
            let edge = size.width*split
            Artboard(project:model.originalProject(),scale:scale)
                .mask(alignment:.leading) { Rectangle().frame(width:edge) }
            HStack {
                Text("原片")
                Spacer()
                Text("调整后")
            }.font(.caption.bold()).padding(8).background(.black.opacity(0.3))
                .frame(height:size.height,alignment:.top)
            ZStack {
                Rectangle().fill(.white).frame(width:1.5)
                Circle().fill(.black.opacity(0.7)).frame(width:36,height:36)
                    .overlay(Circle().stroke(.white,lineWidth:1.5))
                Text("‹  ›").bold()
            }.offset(x:edge-size.width/2)
        } else if developing && section == .focus && focusGuide {
            FocusGuide(layer:model.doc.active,scale:scale)
        } else if developing && section == .optics && showGrid {
            AlignmentGrid()
        } else if developing,section == .heal,let anchor = sampleAnchor {
            RepairGuide(layer:model.doc.active,scale:scale,anchor:anchor,radius:healingRadius,stamping:stamping)
        } else if developing,section == .local, showOverlay,let i = localIndex {
            let c = model.doc.active.masks[i]
            if c.visible { MaskGuide(layer:model.doc.active,correction:c,scale:scale) }
        } else if let rect = dragBox ?? model.selection {
            rect.path(scale).stroke(.black,lineWidth:2)
            rect.path(scale).stroke(.white,style:StrokeStyle(lineWidth:1.5,dash:[5,4]))
            if model.tool == .crop { CropGrid(rect:rect.bounds,scale:scale) }
        }
    }
}

struct MaskGuide:View {
    let layer: Layer
    let correction: Correction
    let scale: CGFloat
    var body:some View {
        Canvas { ctx,size in
            func viewPoint(_ p:CGPoint)->CGPoint {
                let q = layer.onCanvas(p)
                return CGPoint(x:q.x*scale,y:q.y*scale)
            }
            let start = viewPoint(correction.start), end = viewPoint(correction.end)
            if correction.kind == .range || correction.kind == .color { return }
            if correction.kind == .brush {
                if let dab = correction.dabs.last {
                    let p = viewPoint(dab.point)
                    let r = dab.radius*layer.bounds.width*scale
                    let ring = CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)
                    ctx.stroke(Path(ellipseIn:ring),with:.color(.white),lineWidth:1)
                }
                return
            }
            var path = Path()
            if correction.kind == .radial {
                for n in 0...80 {
                    let theta = CGFloat(n)*CGFloat.pi/40
                    let x = correction.start.x+cos(theta)*(correction.end.x-correction.start.x)
                    let y = correction.start.y+sin(theta)*(correction.end.y-correction.start.y)
                    let p = viewPoint(CGPoint(x:x,y:y))
                    if n == 0 { path.move(to:p) } else { path.addLine(to:p) }
                }
            }
            path.move(to:start); path.addLine(to:end)
            if correction.kind == .linear {
                let length = max(1,hypot(end.x-start.x,end.y-start.y))
                let d = max(size.width,size.height)/length
                for p in [start,end] {
                    let x = (end.y-start.y)*d, y = (start.x-end.x)*d
                    path.move(to:CGPoint(x:p.x-x,y:p.y-y))
                    path.addLine(to:CGPoint(x:p.x+x,y:p.y+y))
                }
            }
            ctx.stroke(path,with:.color(.black.opacity(0.6)),lineWidth:2)
            ctx.stroke(path,with:.color(.white),style:StrokeStyle(lineWidth:1,dash:[5,3]))
            for pin in [start,end] {
                let dot = Path(ellipseIn:CGRect(x:pin.x-6,y:pin.y-6,width:12,height:12))
                ctx.fill(dot,with:.color(violet))
                ctx.stroke(dot,with:.color(.white),lineWidth:2)
            }
        }.clipped().allowsHitTesting(false)
    }
}

extension Editor {
    func originalProject()->Project {
        var result = doc
        result.active = doc.active.ungraded
        return result
    }
}

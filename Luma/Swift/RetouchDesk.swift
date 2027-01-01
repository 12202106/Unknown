import SwiftUI
import Foundation

extension Studio {
    var healTools:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                ForEach([true,false],id:\.self) { mode in
                    Button { healing = mode } label: {
                        Text(mode ? "修复画笔" : "仿制图章").font(.subheadline)
                            .frame(maxWidth:.infinity).frame(height:34)
                            .background(healing == mode ? violet.opacity(0.2) : .white.opacity(0.04),in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
            if choosingAnchor || sampleAnchor == nil {
                Text("按住并拖动取样圈，松手确定纹理来源。").font(.caption).foregroundStyle(violet)
            } else {
                HStack {
                    Text("涂抹要修复的区域").font(.caption)
                    Spacer()
                    Button("重新取样") { choosingAnchor = true; sampleAnchor = nil }.font(.caption)
                }
            }
            FineSlider(label:"半径 %",value:healingRadius,range:0.01...0.2,changed:{ healingRadius = $0 },ended:{})
            FineSlider(label:"羽化",value:healingSoftness,range:0...1,changed:{ healingSoftness = $0 },ended:{})
            FineSlider(label:"不透明度",value:healingOpacity,range:0...1,changed:{ healingOpacity = $0 },ended:{})
            HStack {
                Text("已修复 \(model.doc.active.repairs.count) 笔")
                Spacer()
                Button("移除末笔") {
                    model.checkpoint("移除修复")
                    model.doc.active.repairs.removeLast()
                }.disabled(model.doc.active.repairs.isEmpty)
            }.font(.caption)
        }
    }

    func paintRepair(_ point:CGPoint) {
        let p = model.doc.active.normalized(point)
        guard (0...1).contains(p.x) && (0...1).contains(p.y) else { return }
        guard let source = sampleAnchor, !choosingAnchor else {
            choosingAnchor = true
            sampleAnchor = p
            return
        }
        if !stamping {
            guard model.doc.active.repairs.count<64 else { model.notice = "已达到 64 笔修复上限"; return }
            model.checkpoint(healing ? "修复画笔" : "仿制图章")
            stamping = true
            model.doc.active.repairs.append(RepairStroke(source:source,trail:[p],radius:healingRadius,
                softness:healingSoftness,opacity:healingOpacity,matchTone:healing))
        } else if var last = model.doc.active.repairs.last, let q = last.trail.last {
            let n = min(180,1+Int(hypot(p.x-q.x,p.y-q.y)/max(0.003,healingRadius*0.35)))
            for i in 1...n where last.trail.count<2048 {
                let k = CGFloat(i)/CGFloat(n)
                last.trail.append(CGPoint(x:q.x+k*(p.x-q.x),y:q.y+k*(p.y-q.y)))
            }
            let index = model.doc.active.repairs.count-1
            model.doc.active.repairs[index] = last
        }
    }
}

struct RepairGuide: View {
    let layer: Layer
    let scale: CGFloat
    let anchor: CGPoint
    let radius: Double
    let stamping: Bool
    var body:some View {
        Canvas { ctx,_ in
            var source = anchor
            var path = Path()
            let r = CGFloat(radius)*layer.bounds.width*scale
            if stamping, let stroke = layer.repairs.last, let a = stroke.trail.first, let b = stroke.trail.last {
                source.x += b.x-a.x
                source.y += b.y-a.y
                let dest = layer.onCanvas(b)
                let box = CGRect(x:dest.x*scale-r,y:dest.y*scale-r,width:2*r,height:2*r)
                ctx.stroke(Path(ellipseIn:box),with:.color(.white),lineWidth:1)
            }
            let p = layer.onCanvas(source)
            let x = p.x*scale, y = p.y*scale
            path.move(to:CGPoint(x:x-6,y:y)); path.addLine(to:CGPoint(x:x+6,y:y))
            path.move(to:CGPoint(x:x,y:y-6)); path.addLine(to:CGPoint(x:x,y:y+6))
            ctx.stroke(path,with:.color(.black),lineWidth:3)
            ctx.stroke(path,with:.color(.white),lineWidth:1.5)
            let area = CGRect(x:x-r,y:y-r,width:2*r,height:2*r)
            ctx.stroke(Path(ellipseIn:area),with:.color(.white),style:StrokeStyle(lineWidth:1,dash:[4,3]))
        }.clipped()
    }
}

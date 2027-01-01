import SwiftUI
import Foundation

extension Studio {
    var profileTools:some View {
        let active = model.doc.active.grade.rendering.profile
        return VStack(alignment:.leading,spacing:9) {
            ForEach(0..<2,id:\.self) { row in
                HStack(spacing:6) {
                    ForEach(0..<3,id:\.self) { col in
                        let item = FilmProfile.allCases[row*3+col]
                        Button {
                            model.checkpoint("配置 · "+item.rawValue)
                            model.doc.active.grade.rendering.profile = item
                        } label: {
                            Text(item.rawValue).font(.subheadline)
                                .frame(maxWidth:.infinity).frame(height:36)
                                .foregroundStyle(item==active ? studioTint : .white)
                                .background(item==active ? studioTint.opacity(0.18) : .white.opacity(0.06),
                                            in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain)
                    }
                }
            }
            level("配置强度",\.rendering.amount,range:0...1).disabled(active == .standard)
            Text("更改基础色彩，保留已有的曲线、混色和局部调整。").font(.caption).opacity(0.7)
        }
    }

    var calibrationTools:some View {
        let shade = [rgb(0xff585b),rgb(0x5be581),rgb(0x469cff)][primary]
        return VStack(spacing:9) {
            choices(["红原色","绿原色","蓝原色"],selection:$primary)
            level("色相偏移",\.rendering.primaries[primary].shift,colors:[.cyan,shade,.yellow])
            level("原色饱和度",\.rendering.primaries[primary].gain,colors:[.gray,shade])
            Divider()
            level("阴影色调",\.rendering.shadowTint,colors:[.green,.purple])
        }
    }

    var focusTools:some View {
        VStack(spacing:7) {
            choices(["径向","移轴"],selection:Binding(get:{ model.doc.active.grade.focus.linear ? 1 : 0 },
                set:{ v in
                    model.checkpoint("虚化形状")
                    model.doc.active.grade.focus.linear = v == 1
                }))
            HStack {
                Text("拖动照片设置焦点").opacity(0.78)
                Spacer()
                Button(focusGuide ? "隐藏辅助线" : "显示辅助线") { focusGuide.toggle() }
            }.font(.caption)
            level("虚化强度",\.focus.amount,range:0...1)
            level("清晰范围",\.focus.size,range:0...1)
            level("过渡",\.focus.feather,range:0...1)
        }
    }

    func placeFocus(_ p:CGPoint) {
        let point = model.doc.active.normalized(p)
        guard (0...1).contains(point.x),(0...1).contains(point.y),model.doc.active.editable else { return }
        editStart("焦点位置")
        model.doc.active.grade.focus.center = point
    }

    var smallHistogram:some View {
        Group {
            if let proof = PhotoCache.shared.render(displayDoc.active,scale:0.5,fast:quickProof,warnings:clipWarning && !compare) {
                Histogram(bins:proof.bins,height:44)
                    .padding(5).frame(width:130)
                    .background(.black.opacity(0.6),in:RoundedRectangle(cornerRadius:9))
            }
        }.padding(7).allowsHitTesting(false)
    }
}

struct FocusGuide:View {
    let layer:Layer
    let scale:CGFloat
    var body:some View {
        Canvas { ctx,size in
            let focus = layer.grade.focus
            let center = layer.onCanvas(focus.center)
            let x = center.x*scale, y = center.y*scale
            let radius = min(layer.bounds.width,layer.bounds.height)*scale*CGFloat(focus.size)*0.68
            let dot = Path(ellipseIn:CGRect(x:x-5,y:y-5,width:10,height:10))
            var lines = Path()
            if focus.linear {
                let rad = layer.angle*Double.pi/180
                let d = max(size.width,size.height)*2
                for side in [-radius,radius] {
                    let cx = x-side*sin(rad), cy = y+side*cos(rad)
                    lines.move(to:CGPoint(x:cx-d*cos(rad),y:cy-d*sin(rad)))
                    lines.addLine(to:CGPoint(x:cx+d*cos(rad),y:cy+d*sin(rad)))
                }
            } else {
                lines = Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2))
            }
            ctx.stroke(lines,with:.color(.black.opacity(0.5)),lineWidth:1.5)
            ctx.stroke(lines,with:.color(.white),style:StrokeStyle(lineWidth:1,dash:[6,4]))
            ctx.fill(dot,with:.color(studioTint))
            ctx.stroke(dot,with:.color(.white),lineWidth:1.5)
        }.clipped().allowsHitTesting(false)
    }
}

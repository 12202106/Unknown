import SwiftUI
import Foundation

private let inks = [Color.white,rgb(0xff646f),rgb(0x57e5a4),rgb(0x569dff)]

struct Histogram: View {
    let bins: [[Int]]
    var body: some View {
        Canvas { ctx,size in
            let most = max(1,bins.map { $0.max() ?? 0 }.max() ?? 0)
            for c in 0..<3 {
                var path = Path()
                path.move(to:CGPoint(x:0,y:size.height))
                for i in 0..<64 {
                    let low = bins[c][max(0,i-1)]
                    let high = bins[c][min(63,i+1)]
                    let mean = CGFloat(low + 2*bins[c][i] + high)/4
                    let ratio = sqrt(mean/CGFloat(most))
                    path.addLine(to:CGPoint(x:CGFloat(i)/63*size.width,y:(1-ratio)*size.height))
                }
                path.addLine(to:CGPoint(x:size.width,y:size.height))
                path.closeSubpath()
                ctx.fill(path,with:.color(inks[c+1].opacity(0.43)))
                ctx.stroke(path,with:.color(inks[c+1].opacity(0.82)),lineWidth:0.8)
            }
        }.frame(height:65).background(.black.opacity(0.33),in:RoundedRectangle(cornerRadius:8))
    }
}

struct CurvePlot: View {
    let curve: Transfer
    let channel: Int
    let selected: Int

    var body: some View {
        Canvas { ctx,size in
            let w = size.width-16, h = size.height-16
            func at(_ x:CGFloat,_ y:CGFloat)->CGPoint { CGPoint(x:8+w*x,y:8+h*(1-y)) }
            var grid = Path()
            for i in 0...4 {
                let k = CGFloat(i)/4
                grid.move(to:at(k,0)); grid.addLine(to:at(k,1))
                grid.move(to:at(0,k)); grid.addLine(to:at(1,k))
            }
            ctx.stroke(grid,with:.color(.white.opacity(0.15)),lineWidth:0.75)
            var ref = Path()
            ref.move(to:at(0,0)); ref.addLine(to:at(1,1))
            ctx.stroke(ref,with:.color(.white.opacity(0.4)),style:StrokeStyle(lineWidth:1,dash:[3,4]))
            var line = Path()
            line.move(to:at(0,curve.map(0)))
            for i in 1...96 {
                let x = CGFloat(i)/96
                line.addLine(to:at(x,curve.map(x)))
            }
            ctx.stroke(line,with:.color(inks[channel]),lineWidth:2)
            for i in curve.knots.indices {
                let p = at(curve.knots[i].x,curve.knots[i].y)
                let dot = Path(ellipseIn:CGRect(x:p.x-5,y:p.y-5,width:10,height:10))
                ctx.fill(dot,with:.color(i == selected ? violet : rgb(0x14141b)))
                ctx.stroke(dot,with:.color(inks[channel]),lineWidth:1.8)
            }
        }
    }
}

extension Studio {
    func openGrading() {
        selectPhoto()
        panel = .tune
    }
    func selectPhoto() {
        if !model.doc.active.hasPhoto, let i = model.doc.layers.lastIndex(where: { $0.hasPhoto && $0.visible }) {
            model.doc.index = i
        }
    }

    var transfer: Transfer { model.doc.active.grade.curves[channel] }

    func dragPoint(_ p:CGPoint, size:CGSize) {
        let w = max(1,size.width-16), h = max(1,size.height-16)
        var x = min(1,max(0,(p.x-8)/w))
        let y = min(1,max(0,1-(p.y-8)/h))
        var points = transfer.knots
        if trackingPoint == nil {
            var index = 0
            var best: CGFloat = .infinity
            for i in points.indices {
                let dx = (x-points[i].x)*w
                let dy = (y-points[i].y)*h
                let distance = dx*dx + dy*dy
                if distance < best { best = distance; index = i }
            }
            model.checkpoint("曲线 · " + ["RGB","红","绿","蓝"][channel])
            if best > 400, points.count < 15, let slot = points.firstIndex(where: { $0.x > x }),
               slot > 0, x-points[slot-1].x > 0.02, points[slot].x-x > 0.02 {
                points.insert(CGPoint(x:x,y:y),at:slot)
                index = slot
            }
            trackingPoint = index
            selectedPoint = index
        }
        guard let i = trackingPoint,points.indices.contains(i) else { return }
        if i == 0 { x = 0 }
        else if i == points.count-1 { x = 1 }
        else { x = min(points[i+1].x-0.01,max(points[i-1].x+0.01,x)) }
        points[i] = CGPoint(x:x,y:y)
        model.doc.active.grade.curves[channel].knots = points
    }

    var curveEditor: some View {
        let index = min(selectedPoint,transfer.knots.count-1)
        let p = transfer.knots[index]
        return VStack(spacing:8) {
            HStack(spacing:4) {
                Text("曲线").font(.subheadline.bold())
                Spacer()
                ForEach(0..<4,id:\.self) { i in
                    Button { channel = i; selectedPoint = 0 } label: {
                        Text(["RGB","R","G","B"][i]).font(.system(size:12,weight:.bold))
                            .foregroundStyle(inks[i]).frame(width:36,height:30)
                            .background(i == channel ? inks[i].opacity(0.18) : Color.clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
            GeometryReader { geo in
                CurvePlot(curve:transfer,channel:channel,selected:index)
                    .background(rgb(0x111219),in:RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                    .highPriorityGesture(DragGesture(minimumDistance:0).onChanged { value in
                        dragPoint(value.location,size:geo.size)
                    }.onEnded { _ in
                        trackingPoint = nil
                        model.revision += 1
                    })
            }.frame(height:190)
            LinearGradient(colors:[.black,.white],startPoint:.leading,endPoint:.trailing)
                .frame(height:5).clipShape(Capsule())
            HStack(spacing:10) {
                Text("输入 \(Int((p.x*255).rounded()))   输出 \(Int((p.y*255).rounded()))")
                    .monospacedDigit().opacity(0.8)
                Spacer()
                Button("删点") {
                    model.checkpoint("删除曲线点")
                    model.doc.active.grade.curves[channel].knots.remove(at:index)
                    selectedPoint = 0
                }.disabled(index == 0 || index == transfer.knots.count-1)
                Button("重置") {
                    model.checkpoint("重置通道")
                    model.doc.active.grade.curves[channel] = Transfer()
                    selectedPoint = 2
                }
            }.font(.caption)
        }
    }

    func gradeSlider(_ label:String,_ key:WritableKeyPath<Grade,Double>,limit:Double = 1) -> some View {
        let value = model.doc.active.grade[keyPath:key]
        return VStack(spacing:0) {
            HStack {
                Text(label)
                Spacer()
                Text(limit == 1 ? "\(Int((value*100).rounded()))" : String(format:"%+.2f EV",value))
                    .monospacedDigit().foregroundStyle(violet)
            }.font(.system(size:12,weight:.medium))
            Slider(value:Binding(get:{ model.doc.active.grade[keyPath:key] },set:{ newValue in
                if !sliderActive { model.checkpoint(label); sliderActive = true }
                model.doc.active.grade[keyPath:key] = newValue
            }),in:-limit...limit,onEditingChanged:{ active in
                if !active { sliderActive = false; model.revision += 1 }
            }).controlSize(.small)
        }
    }

    var photoTools: some View {
        VStack(spacing:12) {
            HStack {
                #if os(iOS)
                Text("RGB 直方图")
                #else
                Text("渐变色分布")
                #endif
                Spacer()
                Button(model.doc.active.grade.enabled ? "查看原色" : "查看调整") {
                    model.checkpoint("切换曲线与光色")
                    model.doc.active.grade.enabled.toggle()
                }
            }.font(.caption)
            Histogram(bins:model.doc.active.distribution())
            Divider()
            VStack(spacing:12) {
                curveEditor
                Divider()
                HStack { Text("光线").font(.subheadline.bold()); Spacer() }
                gradeSlider("曝光",\.exposure,limit:4)
                gradeSlider("高光",\.highlights)
                gradeSlider("阴影",\.shadows)
                gradeSlider("白色色阶",\.whites)
                gradeSlider("黑色色阶",\.blacks)
                Divider()
                HStack { Text("白平衡").font(.subheadline.bold()); Spacer() }
                gradeSlider("色温",\.warmth)
                gradeSlider("色调",\.tint)
            }.disabled(!model.doc.active.grade.enabled).opacity(model.doc.active.grade.enabled ? 1 : 0.5)
        }
    }
}

extension Studio {
    var gradingControls: some View {
        VStack(spacing:0) {
            HStack {
                Text("调色").font(.headline)
                Spacer()
                Button("完成") { panel = nil }.frame(height:44)
            }.padding(.horizontal,18)
            ScrollView { tunePanel }
        }.glassEffect(.regular,in:RoundedRectangle(cornerRadius:24))
    }

    @ViewBuilder func gradingWorkspace(size:CGSize) -> some View {
        if size.width > size.height {
            HStack(spacing:10) {
                stage.allowsHitTesting(false)
                gradingControls.frame(width:min(325,size.width*0.46))
            }
        } else {
            VStack(spacing:8) {
                stage.allowsHitTesting(false)
                gradingControls.frame(height:size.height*0.53)
            }
        }
    }
}

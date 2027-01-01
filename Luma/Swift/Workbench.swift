import SwiftUI
import Foundation

extension Studio {
    func adjustSlider(_ title:String, _ key: WritableKeyPath<Tone,Double>,
                      _ range: ClosedRange<Double>, _ multiplier:Double = 1) -> some View {
        let value = model.doc.active.tone[keyPath:key]
        return VStack(spacing:1) {
            HStack { Text(title); Spacer(); Text("\(Int(value*multiplier))").monospacedDigit() }.font(.caption)
            Slider(value:Binding(get:{ model.doc.active.tone[keyPath:key] },set:{ v in
                if !sliderActive { model.checkpoint(title); sliderActive = true }
                model.doc.active.tone[keyPath:key] = v
            }),in:range,onEditingChanged:{ active in
                if !active { sliderActive = false; model.revision += 1 }
            })
        }
    }

    var tunePanel: some View {
        VStack(spacing:8) {
            heading("图层效果")
            Text(model.doc.active.title).font(.caption).lineLimit(1).foregroundStyle(studioTint)
            if model.doc.active.hasPhoto {
                Button("打开照片调色") { openGrading() }
            } else {
                Button("选择照片层以调整曲线") { selectPhoto() }
            }
            Divider()
            VStack {
                adjustSlider("亮度",\.brightness,-1...1,100)
                #if os(iOS)
                adjustSlider("对比度",\.contrast,0...3,100)
                adjustSlider("饱和度",\.saturation,0...3,100)
                adjustSlider("色相",\.hue,-180...180)
                #endif
                adjustSlider("投影半径",\.shadow,0...100)
                Button("恢复默认值") {
                    model.checkpoint("还原调色")
                    model.doc.active.tone = Tone()
                    model.doc.active.grade = Grade()
                }.buttonStyle(.glass)
            }.disabled(!model.doc.active.editable)
        }.padding(16)
    }

    var transformPanel: some View {
        VStack(spacing:10) {
            heading("变换与蒙版")
            Text(model.doc.active.title).foregroundStyle(studioTint).lineLimit(1)
            VStack(spacing:12) {
                HStack {
                    Button("缩小") { model.resizeActive(0.9) }
                    Button("放大") { model.resizeActive(1.1) }
                    Button("镜像") { model.checkpoint("水平翻转"); model.doc.active.flip.toggle() }
                }.buttonStyle(.glass)
                Text("旋转   \(Int(model.doc.active.angle))°")
                Slider(value: Binding(get:{model.doc.active.angle},set:{ value in
                    if !sliderActive { model.checkpoint("旋转"); sliderActive = true }
                    model.doc.active.angle = value
                }),in:-180...180,onEditingChanged:{ active in
                    if !active { sliderActive = false; model.revision += 1 }
                })
                Divider()
                line("从选区建立蒙版","rectangle.dashed") { model.makeMask() }
                if model.doc.active.maskRegion != nil {
                    HStack {
                        Text("羽化 \(Int(model.doc.active.maskFeather ?? 0)) px").font(.caption)
                        Slider(value:Binding(get:{ model.doc.active.maskFeather ?? 0 },set:{ value in
                            editStart("图层蒙版羽化")
                            model.doc.active.maskFeather = value
                        }),in:0...160,onEditingChanged:{ if !$0 { editEnd() } })
                    }
                    line("反转蒙版","arrow.uturn.backward") {
                        model.checkpoint("反转蒙版"); model.doc.active.inverted.toggle()
                    }
                    line(model.doc.active.maskOff ? "启用蒙版" : "停用蒙版","eye") {
                        model.checkpoint("切换蒙版"); model.doc.active.maskOff.toggle()
                    }
                    line("删除蒙版","trash") { model.checkpoint("删除蒙版"); model.doc.active.maskRegion = nil }
                }
            }.disabled(!model.doc.active.editable)
            Button("完成") { panel = nil; inspector = 0 }.buttonStyle(.glassProminent)
        }.padding(16)
    }
}

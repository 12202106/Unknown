import SwiftUI
import Foundation

extension Studio {
    var compactRail: some View {
        ScrollView {
            VStack(spacing:0) {
                HStack {
                    icon("square.3.layers.3d","图层") { panel = .layers }
                    icon("ellipsis","更多工具") { panel = .pro }
                }
                ForEach(0..<6,id:\.self) { n in
                    HStack {
                        toolButton(Tool.allCases[n*2],size:42)
                        toolButton(Tool.allCases[n*2+1],size:42)
                    }
                }
            }
        }.frame(width:104).glassEffect(.regular,in:RoundedRectangle(cornerRadius:20))
    }

    var sideMenus: some View {
        HStack(spacing:0) {
            Button("文件") { panel = .file }.frame(maxWidth:.infinity)
            Button("工具") { panel = developing ? .modules : .pro }.frame(maxWidth:.infinity)
            Button("滤镜") { choose(.adjust) }.frame(maxWidth:.infinity)
            Button("命令") { openConsole() }.frame(maxWidth:.infinity)
            Button("隐藏") { hidePanels = true }.frame(maxWidth:.infinity)
        }
        .font(.system(size:13,weight:.medium)).buttonStyle(.plain)
        .frame(height:36).padding(.horizontal,8)
    }

    var inspectorPanel: some View {
        VStack(spacing: 4) {
            sideMenus
            Divider()
            HStack(spacing:3) {
                ForEach(0..<4,id:\.self) { n in
                    Button { inspector = n; if n == 1 { openGrading() } } label: {
                        Text(["图层","调色","历史","变换"][n]).font(.system(size:14,weight:.medium))
                            .frame(maxWidth:.infinity).frame(height:34)
                            .background(n == inspector ? violet.opacity(0.3) : Color.clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal,10)
            if inspector == 0 {
            HStack {
                Text("色板").font(.headline)
                Spacer()
                swatch
                Button("编辑") { panel = .color }.font(.caption)
            }.padding(.horizontal,16)
            HStack(spacing:4) {
                ForEach(palette,id:\.self) { c in
                    Button { model.color = c } label: {
                        RoundedRectangle(cornerRadius:5).fill(rgb(c))
                            .frame(height:24).overlay(RoundedRectangle(cornerRadius:5)
                                .stroke(.white,lineWidth:c == model.color ? 2 : 0))
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal,14)
            Divider().padding(.vertical,6)
                layerPanel
            }
            if inspector == 1 { layerPanel }
            if inspector == 2 { historyPanel }
            if inspector == 3 { ScrollView { transformPanel } }
        }.padding(.vertical,8)
    }

    var proPanel: some View {
        VStack(spacing:5) {
            heading("工具与工作区")
            ForEach(0..<3,id:\.self) { row in
                HStack(spacing:4) {
                    ForEach(0..<4,id:\.self) { col in
                        let t = Tool.allCases[row*4+col]
                        Button { panel = nil; choose(t) } label: {
                            VStack(spacing:6) {
                                Glyph(name:t.symbol).frame(height:24)
                                Text(t.rawValue).font(.caption)
                            }.frame(maxWidth:.infinity).frame(height:60)
                                .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain)
                    }
                }
            }
            line("变换与蒙版","square.on.square") { panel = .transform }
            line("调色工作区","slider.horizontal.3") { openGrading() }
            line("图层效果与投影","square.3.layers.3d") { panel = .tune }
            line("历史记录","arrow.uturn.backward") { panel = .history }
            line("离线命令与引擎","terminal") { openConsole() }
        }.padding(16)
    }

    var historyPanel: some View {
        let states = model.past + [model.doc] + Array(model.future.reversed())
        return VStack {
            heading("历史记录")
            ScrollView {
                VStack(spacing:4) {
                    ForEach(Array(states.indices.reversed()),id:\.self) { index in
                        let delta = index-model.past.count
                        Button {
                            model.jump(delta)
                            if developing && !model.doc.active.hasPhoto { switchMode(false) }
                            maskIndex = 0
                            panel = nil
                        } label: {
                            HStack {
                                Text("\(index+1)").font(.caption).monospacedDigit().opacity(0.6)
                                Text(states[index].lastAction).lineLimit(1)
                                Spacer()
                                if delta == 0 { Image(systemName:"checkmark") }
                            }.padding(.horizontal,12).frame(height:40)
                                .background(delta == 0 ? violet.opacity(0.3) : .white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                                .opacity(delta>0 ? 0.45 : 1)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(16)
    }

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
            Text(model.doc.active.title).font(.caption).lineLimit(1).foregroundStyle(violet)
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
            Text(model.doc.active.title).foregroundStyle(violet).lineLimit(1)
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

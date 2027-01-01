import SwiftUI
import Foundation

extension Studio {
    private func selectLayer(_ index:Int) {
        guard model.doc.layers.indices.contains(index) else { return }
        model.doc.index = index
        if developing && !model.doc.active.hasPhoto { switchMode(false) }
        maskIndex = 0
        sampleAnchor = nil
        rawTuning = model.doc.active.raw?.tuning ?? RawTuning()
        eyedropper = false
    }

    var layerActions: some View {
        Menu {
            Button("重命名",systemImage:"pencil") { renameValue = model.doc.active.title; panel = .rename }
            if model.doc.active.kind == .text {
                Button("编辑文字",systemImage:"textformat") { editText() }.disabled(!model.doc.active.editable)
            }
            Button("变换与蒙版",systemImage:"square.on.square") { panel = .transform }
            Button("效果与投影",systemImage:"circle.lefthalf.filled") { panel = .tune }
            Divider()
            Button("向下合并",systemImage:"arrow.down.to.line") {
                compositeLayers(mergeDown:true)
            }.disabled(model.doc.index == 0)
            Button("盖印可见图层",systemImage:"square.stack.3d.up") { compositeLayers(mergeDown:false) }
        } label: { Label("图层选项",systemImage:"ellipsis.circle") }.labelStyle(.iconOnly)
    }

    var layerPanel:some View {
        VStack(spacing:6) {
            VStack(spacing:0) {
                HStack {
                    Picker("混合模式",selection:Binding(get:{model.doc.active.blend},set:{ new in
                        model.checkpoint("混合模式")
                        model.doc.active.blend = new
                    })) {
                        ForEach(Blend.allCases,id:\.self) { mode in Text(mode.rawValue).tag(mode) }
                    }.labelsHidden()
                    Spacer()
                    Text("不透明度 \(Int(model.doc.active.opacity*100))%").font(.subheadline.monospacedDigit())
                }
                Slider(value:Binding(get:{ model.doc.active.opacity },set:{ value in
                    editStart("图层不透明度")
                    model.doc.active.opacity = value
                }),in:0...1,onEditingChanged:{ if !$0 { editEnd() } }).accessibilityLabel("图层不透明度")
            }.disabled(model.doc.active.locked).padding(.horizontal,16)
            List {
                ForEach(Array(model.doc.layers.indices.reversed()),id:\.self) { i in
                    let layer = model.doc.layers[i]
                    HStack(spacing:5) {
                        Button(layer.visible ? "隐藏" : "显示",systemImage:layer.visible ? "eye" : "eye.slash") {
                            model.checkpoint("图层显隐")
                            model.doc.layers[i].visible.toggle()
                        }.labelStyle(.iconOnly).frame(width:34,height:44)
                        Button {
                            selectLayer(i)
                            if panel == .layers { panel = nil }
                        } label: {
                            HStack {
                                thumbnail(layer)
                                Text(layer.title).lineLimit(1)
                                Spacer(minLength:0)
                            }.contentShape(.rect)
                        }
                        Button(layer.locked ? "解锁" : "锁定",systemImage:layer.locked ? "lock.fill" : "lock.open") {
                            model.checkpoint("图层锁定")
                            model.doc.layers[i].locked.toggle()
                        }.labelStyle(.iconOnly).frame(width:34,height:44)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(model.doc.index == i ? studioTint.opacity(0.16) : Color.clear)
                }
            }.listStyle(.plain).scrollContentBackground(.hidden)
            HStack(spacing:0) {
                icon("plus","新建图层") {
                    switchMode(false)
                    model.add(Layer(name:"图层 \(model.doc.layers.count+1)",kind:.ink,bounds:model.doc.frame))
                }
                icon("square.on.square","复制图层") { model.duplicate() }
                icon("arrow.up","上移一层",disabled:model.doc.index == model.doc.layers.count-1) { model.reorder(1) }
                icon("arrow.down","下移一层",disabled:model.doc.index == 0) { model.reorder(-1) }
                icon("trash","删除图层",disabled:model.doc.layers.count == 1 || model.doc.active.locked) {
                    model.remove()
                    selectLayer(model.doc.index)
                }
            }.padding(.bottom,8)
        }
    }

    func thumbnail(_ layer: Layer) -> some View {
        let size = model.doc.size
        let scale = min(32/size.width,34/size.height)
        return ZStack {
            if layer.kind == .text { Image(systemName:"textformat") }
            else {
                Plane(layer:layer,scale:scale)
                    .frame(width:size.width*scale,height:size.height*scale)
                    .compositingGroup().background(Checker()).clipped()
            }
        }.frame(width:32,height:36).clipShape(RoundedRectangle(cornerRadius:4))
    }

    var effects: some View {
        VStack(spacing:12) {
            heading("图像调整")
            #if os(iOS)
            ZStack {
                Checker()
                if let previewImage { Image(uiImage:previewImage).resizable().scaledToFit() }
            }.frame(height:128).clipShape(RoundedRectangle(cornerRadius:10))
                .task(id: String(effect.rawValue) + ":" + String(amount)) { await refreshPreview() }
            #endif
            Text("当前图层 · \(model.doc.active.title)").lineLimit(1).font(.subheadline)
            Picker("滤镜",selection:$effect) {
                ForEach(Filter.allCases,id:\.self) { item in
                    Text(item.label).tag(item)
                }
            }
            .pickerStyle(.wheel).frame(height:118).clipped()
            .onChange(of:effect) { _,_ in amount = 20 }
            if effect.adjustable {
                HStack {
                    Slider(value:$amount,in:(effect.rawValue<3 ? -100.0 : 1.0)...100)
                    Text("\(Int(amount))").monospacedDigit()
                }
            }
            #if os(iOS)
            Text("ImageMagick · 应用后将栅格化当前图层，可撤销")
                .font(.caption).opacity(0.7)
            Button("应用") { applyFilter() }.buttonStyle(.glassProminent)
            #else
            Text("ImageMagick 滤镜需要 iOS 原生库").font(.caption)
            #endif
        }.padding(18)
    }
}

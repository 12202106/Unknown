import SwiftUI
import Foundation

extension Studio {
    var layerPanel: some View {
        VStack(spacing:8) {
            heading("图层")
            HStack {
                Menu {
                    ForEach(Blend.allCases,id:\.self) { mode in
                        Button(mode.rawValue) { model.checkpoint("混合模式"); model.doc.active.blend = mode }
                    }
                } label: {
                    HStack {
                        Text(model.doc.active.blend.rawValue)
                        Image(systemName:"chevron.down").font(.caption2)
                    }
                }
                Spacer()
                Text("不透明度 \(Int(model.doc.active.opacity*100))%").monospacedDigit()
            }.font(.subheadline)
            Slider(value:Binding(get:{ model.doc.active.opacity },set:{ value in
                if beforeOpacity == nil { beforeOpacity = model.doc; model.checkpoint("图层不透明度") }
                model.doc.active.opacity = value
            }),in:0...1,onEditingChanged:{ dragging in
                if !dragging { beforeOpacity = nil; model.revision += 1 }
            }).disabled(model.doc.active.locked)
            HStack {
                Button("重命名") { renameValue = model.doc.active.title; panel = .rename }
                Spacer()
                #if os(iOS)
                Menu("合并") {
                    Button("向下合并") { compositeLayers(mergeDown:true) }
                        .disabled(model.doc.index == 0)
                    Button("盖印可见图层") { compositeLayers(mergeDown:false) }
                }
                Spacer()
                #endif
                Button("变换与蒙版") { panel = .transform }
            }.font(.system(size:13,weight:.medium))
            Divider()
            ScrollView {
                VStack(spacing:4) {
                    ForEach(Array(model.doc.layers.indices.reversed()), id:\.self) { i in
                        layerRow(i)
                    }
                }
            }
            HStack(spacing:0) {
                icon("plus","新建图层") {
                    model.add(Layer(name:"图层 \(model.doc.layers.count+1)",kind:.ink,bounds:model.doc.frame))
                }
                icon("square.on.square","复制图层") { model.duplicate() }
                icon("arrow.up","上移一层",disabled:model.doc.index == model.doc.layers.count-1) { model.reorder(1) }
                icon("arrow.down","下移一层",disabled:model.doc.index == 0) { model.reorder(-1) }
                icon("trash","删除图层",disabled:model.doc.layers.count == 1 || model.doc.active.locked) { model.remove() }
            }
        }.padding(14)
    }

    func layerRow(_ i: Int) -> some View {
        let layer = model.doc.layers[i]
        return HStack(spacing:0) {
            icon(layer.visible ? "eye" : "eye.slash","显隐图层") {
                model.checkpoint("图层显隐")
                model.doc.layers[i].visible.toggle()
            }
            Button {
                model.doc.index = i
                if panel == .layers { panel = nil }
            } label: {
                HStack(spacing:8) {
                    thumbnail(layer)
                    Text(layer.title).font(.system(size:14)).lineLimit(1)
                    Spacer(minLength:0)
                }.frame(height:48).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if layer.kind == .text && !layer.locked {
                icon("pencil","编辑文字") { model.doc.index = i; editText() }
            }
            icon(layer.locked ? "lock.fill" : "lock.open","锁定或解锁") {
                model.checkpoint("图层锁定")
                model.doc.layers[i].locked.toggle()
            }
        }.background(model.doc.index == i ? violet.opacity(0.24) : Color.clear,
                     in:RoundedRectangle(cornerRadius:13))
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
            ForEach(0..<3,id:\.self) { row in
                HStack(spacing:8) {
                    ForEach(0..<3,id:\.self) { col in
                        let item = Filter.allCases[row*3+col]
                        Button {
                            effect = item
                            amount = 20
                        } label: {
                            Text(item.label).font(.system(size:14)).frame(maxWidth:.infinity).frame(height:40)
                                .background(item == effect ? violet.opacity(0.45) : .white.opacity(0.08), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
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

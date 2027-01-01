import SwiftUI
import Foundation
#if os(iOS)
import UIKit
#endif

extension Studio {
    func choose(_ tool: Tool) {
        if developing { switchMode(false) }
        model.tool = tool
        if tool == .adjust {
            if model.doc.active.kind == .ink && model.doc.active.strokes.isEmpty,
               let i = model.doc.layers.lastIndex(where: { $0.hasPhoto && $0.editable }) { model.doc.index = i }
            panel = .effects
        }
        if tool == .type { showText(at: nil) }
    }

    func toolButton(_ tool: Tool, size: CGFloat) -> some View {
        Button { choose(tool) } label: {
            Glyph(name:tool.symbol)
                .font(.system(size: 19,weight:.medium))
                .frame(width:size,height:44)
                .foregroundStyle(model.tool == tool ? Color.black : Color.white)
                .background { if model.tool == tool { Circle().fill(violet).frame(width: min(size,42),height:min(size,42)) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tool.rawValue)
    }

    var dock: some View {
        GeometryReader { proxy in
            let spacing = max(32, min(54, (proxy.size.width-76)/7))
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    ForEach([Tool.move,.select,.brush,.eraser,.type,.crop], id: \.self) { tool in
                        toolButton(tool,size:spacing)
                    }
                    icon("ellipsis","更多工具") { panel = .pro }.frame(width:spacing)
                }.padding(6).glassEffect(.regular, in: Capsule())
                icon("square.3.layers.3d","图层") { panel = .layers }
                    .frame(width:54,height:54).glassEffect(.regular.interactive(),in:Circle())
            }.frame(width:proxy.size.width)
        }.frame(height:56)
    }

    var toolRail: some View {
        ScrollView {
            VStack(spacing: 1) {
                ForEach(Tool.allCases,id:\.self) { tool in
                    toolButton(tool,size:44)
                    if tool == .select || tool == .eraser || tool == .hand { Divider().frame(width:25) }
                }
                swatch
            }
        }.frame(width:52).padding(.vertical,6).glassEffect(.regular,in:RoundedRectangle(cornerRadius:26))
    }

    var swatch: some View {
        Button { panel = .color } label: {
            Circle().fill(rgb(model.color)).frame(width:26,height:26)
                .overlay(Circle().stroke(Color.white.opacity(0.86),lineWidth:2))
                .frame(width:42,height:44)
        }.buttonStyle(.plain).accessibilityLabel("前景色")
    }

    var properties: some View {
        HStack(spacing: 7) {
            switch model.tool {
            case .brush, .eraser:
                if model.tool == .brush { swatch }
                VStack(alignment:.leading,spacing:1) {
                    Text("大小  \(Int(model.width)) px")
                    Slider(value:$model.width,in:1...240).controlSize(.mini)
                }
                Divider().frame(height:28)
                VStack(alignment:.leading,spacing:1) {
                    Text("不透明度  \(Int(model.opacity*100))%")
                    Slider(value:$model.opacity,in:0.01...1).controlSize(.mini)
                }
            case .move:
                Button("变换") { panel = .transform }
                icon("minus","缩小图层") { model.resizeActive(0.9) }
                icon("plus","放大图层") { model.resizeActive(1.1) }
                icon("scope","图层居中") {
                    guard model.doc.active.editable else { return }
                    model.checkpoint()
                    let b = model.doc.active.bounds
                    model.doc.active.translate(CGSize(width:model.doc.size.width/2-b.midX,height:model.doc.size.height/2-b.midY))
                }
            case .gradient, .shape:
                swatch
                if model.tool == .shape {
                    Button(model.oval ? "椭圆" : "矩形") { model.oval.toggle() }
                } else {
                    Button("交换色") { let color = model.color; model.color = model.secondary; model.secondary = color }
                    Circle().fill(rgb(model.secondary)).frame(width:20,height:20)
                }
                Text("拖动绘制")
            case .mask:
                Button("从选区创建") { model.makeMask() }
                Button("管理蒙版") { panel = .transform }
            case .select, .crop, .lasso:
                if model.tool == .crop { aspectMenu } else { Text(model.selection == nil ? "拖动选区" : "已选") }
                Button("取消") { model.selection = nil }
                if model.tool == .crop { Button("裁剪") { model.crop() } }
                else {
                    Button("通过拷贝") { copySelection() }
                    Button("蒙版") { model.makeMask() }
                }
            case .type:
                swatch
                Button("添加文字") { showText(at:nil) }
                if model.doc.active.kind == .text { Button("编辑") { editText() } }
            case .adjust:
                Button("打开调整") { panel = .effects }
            case .hand:
                Text("平移画布")
                Slider(value:$model.zoom,in:0.3...8)
                Button("复位") { model.fit() }
            }
            if model.tool != .hand {
                icon("hand.raised","平移画布") { model.tool = .hand }
            }
        }
        .font(.system(size:12,weight:.medium)).monospacedDigit()
        .padding(.horizontal,11).frame(maxWidth:580).frame(height:62)
        .glassEffect(.regular,in:RoundedRectangle(cornerRadius:25))
    }

    func overlay(_ current: Panel, size: CGSize) -> some View {
        ZStack(alignment:size.width > size.height ? .trailing : .bottom) {
            Color.black.opacity(0.42).ignoresSafeArea().onTapGesture { panel = nil }
            Group {
                if size.height < 640 && current != .layers && current != .history {
                    ScrollView { contents(current,size:size) }.frame(height:size.height-24)
                } else { contents(current,size:size) }
            }
            .frame(maxWidth:current == .terminal ? 580 : 430)
            .background(rgb(0x23232d).opacity(0.78),in:RoundedRectangle(cornerRadius:30))
            .glassEffect(.regular,in:RoundedRectangle(cornerRadius:30))
            .padding(10)
        }.frame(width:size.width,height:size.height,alignment:size.width > size.height ? .trailing : .bottom)
    }

    @ViewBuilder func contents(_ current:Panel,size:CGSize) -> some View {
                switch current {
                case .modules: modulePicker
                case .output: outputPanel
                case .layers: layerPanel.frame(height:min(470,size.height-20))
                case .rename: renamePanel
                case .file: filePanel
                case .color: colorPanel
                case .text: typePanel
                case .effects: effects
                case .size: newPanel
                case .pro: proPanel
                case .tune: tunePanel
                case .history: historyPanel.frame(height:min(470,size.height-20))
                case .terminal: terminalPanel
                case .transform: transformPanel
                }
    }

    func heading(_ title: String) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            if panel != nil { icon("xmark","关闭") { panel = nil } }
        }.frame(height:42)
    }

    func line(_ title: String,_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            HStack(spacing:14) {
                Glyph(name:symbol).foregroundStyle(violet).frame(width:24)
                Text(title).font(.system(size:16,weight:.medium))
                Spacer()
                Image(systemName:"chevron.right").font(.caption).opacity(0.45)
            }.frame(height:44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var filePanel: some View {
        VStack(spacing: 3) {
            heading("Luma")
            line("工具与工作区","slider.horizontal.3") { panel = .pro }
            line(hidePanels ? "显示操作面板" : "专注画布","viewfinder") { hidePanels.toggle(); panel = nil }
            line("新建画布","plus.square") { panel = .size }
            #if os(iOS)
            line("打开 RAW 文件","camera.aperture") { requestRaw() }
            line("打开照片","photo") { importingLayer = false; panel = nil; showPhotos = true }
            line("置入照片为图层","photo.badge.plus") { importingLayer = true; panel = nil; showPhotos = true }
            line("打开分层工程","folder") { panel = nil; openingRaw = false; showFiles = true }
            #endif
            line("打开摄影样片","mountain.2") { model.replace(.summit()); panel = nil; switchMode(true) }
            line("打开示例海报","mountain.2") { model.replace(.alpine()); panel = nil; switchMode(false) }
            line("适合屏幕","viewfinder") { model.fit(); panel = nil }
        }.padding(18)
    }

    var newPanel: some View {
        VStack(spacing: 5) {
            heading("新建画布")
            line("海报   1080 × 1350","rectangle.portrait") { new(1080,1350) }
            line("正方形   1200 × 1200","square") { new(1200,1200) }
            line("横屏   1920 × 1080","rectangle") { new(1920,1080) }
            line("手机壁纸   1290 × 2796","iphone") { new(1290,2796) }
        }.padding(18)
    }

    func new(_ w: CGFloat,_ h: CGFloat) {
        model.replace(.blank(width:w,height:h)); switchMode(false)
        panel = nil
    }

    var colorPanel: some View {
        VStack(spacing:14) {
            heading("前景色")
            ForEach(0..<2,id:\.self) { row in
                HStack(spacing:14) {
                    ForEach(0..<5,id:\.self) { col in
                        let value = palette[row*5+col]
                        Button { model.color = value; panel = nil } label: {
                            Circle().fill(rgb(value)).frame(width:44,height:44)
                                .overlay(Circle().stroke(.white,lineWidth:model.color == value ? 3 : 0))
                        }.buttonStyle(.plain)
                    }
                }
            }
            #if os(iOS)
            ColorPicker("自定义颜色",selection:$rgbChoice,supportsOpacity:false)
                .onAppear { rgbChoice = rgb(model.color) }
                .onChange(of:rgbChoice) { _, color in
                    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
                    if UIColor(color).getRed(&r,green:&g,blue:&b,alpha:nil) {
                        func channel(_ v:CGFloat)->UInt32 { UInt32((min(1,max(0,v))*255).rounded()) }
                        model.color = channel(r)<<16 | channel(g)<<8 | channel(b)
                    }
                }
            #endif
        }.padding(20)
    }

    func showText(at p: CGPoint?) {
        editingText = false
        textValue = ""
        textSize = min(200,model.doc.size.width/12)
        position = p
        panel = .text
    }

    func editText() {
        guard model.doc.active.editable else { return }
        editingText = true
        textValue = model.doc.active.name
        textSize = model.doc.active.fontSize
        model.color = model.doc.active.color
        panel = .text
    }

    var typePanel: some View {
        VStack(spacing:14) {
            heading(editingText ? "编辑文字" : "添加文字")
            TextField("输入文字",text:$textValue).textFieldStyle(.roundedBorder)
            HStack {
                Text("\(Int(textSize)) px").monospacedDigit()
                Slider(value:$textSize,in:4...max(360,textSize))
            }
            HStack {
                ForEach(palette,id:\.self) { value in
                    Button { model.color = value } label: {
                        Circle().fill(rgb(value)).frame(width:22,height:22)
                            .overlay(Circle().stroke(.white,lineWidth:model.color == value ? 2 : 0))
                    }.buttonStyle(.plain)
                }
            }
            Button("完成") { saveText() }.buttonStyle(.glassProminent).disabled(textValue.isEmpty)
        }.padding(18)
    }

    func saveText() {
        let value = String(textValue.prefix(100))
        if editingText {
            model.checkpoint()
            model.doc.active.name = value
            model.doc.active.color = model.color
            let mid = model.doc.active.bounds.midY
            model.doc.active.fontSize = textSize
            model.doc.active.bounds.size.height = textSize*1.4
            model.doc.active.bounds.origin.y = mid-textSize*0.7
        } else {
            let center = position ?? CGPoint(x:model.doc.size.width/2,y:model.doc.size.height/2)
            let box = CGRect(x:center.x-model.doc.size.width/2,y:center.y-textSize*0.7,
                             width:model.doc.size.width,height:textSize*1.4)
            model.add(Layer(name:value,kind:.text,bounds:box,color:model.color,fontSize:textSize))
        }
        model.tool = .move
        panel = nil
    }
}

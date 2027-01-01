import SwiftUI

extension Panel {
    var title:String {
        switch self {
        case .modules: "调整工具"
        case .presets: "预设"
        case .output: "导出照片"
        case .layers: "图层"
        case .color: "前景色"
        case .text: "文字"
        case .effects: "ImageMagick"
        case .size: "新建画布"
        case .pro: "工具"
        case .terminal: "离线命令"
        case .tune: "图层效果"
        case .history: "历史记录"
        case .transform: "变换与蒙版"
        case .rename: "重命名图层"
        }
    }
}

extension Studio {
    var inspectorSheet: some View {
        NavigationStack {
            Group {
                if let current = panel {
                    switch current {
                    case .modules: adjustmentList
                    case .layers: layerPanel
                    case .pro: toolList
                    case .history: historyPanel
                    case .output: outputPanel
                    case .terminal: terminalPanel
                    default:
                        ScrollView {
                            switch current {
                            case .presets: presetTools.padding(16)
                            case .rename: renamePanel
                            case .color: colorPanel
                            case .text: typePanel
                            case .effects: effects
                            case .size: newPanel
                            case .tune: tunePanel
                            case .transform: transformPanel
                            default: EmptyView()
                            }
                        }
                    }
                }
            }
            .navigationTitle(panel?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button("关闭",systemImage:"xmark") { panel = nil }
                }
                if panel == .layers {
                    ToolbarItem(placement:.primaryAction) { layerActions }
                }
            }
            .disabled(busy)
            .overlay { if busy { progressHUD } }
            .alert("Luma",isPresented:noticePresented(inSheet:true)) {
                Button("好",role:.cancel) { model.notice = nil }
            } message: { Text(model.notice ?? "") }
        }
        .tint(studioTint)
        .presentationDetents([.medium,.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(busy)
    }

    private var adjustmentList: some View {
        List {
            moduleRows("光影与色彩",[.light,.curve,.color,.mixer,.wheels,.profile,.calibration])
            moduleRows("细节与镜头",[.effects,.detail,.optics,.focus,.raw])
            moduleRows("局部与版本",[.local,.heal,.looks,.versions])
        }
    }

    private func moduleRows(_ title:String,_ items:[DevelopSection]) -> some View {
        Section(title) {
            ForEach(items,id:\.self) { item in
                Button {
                    openPhotoTool(item)
                    expandedTools = true
                } label: {
                    HStack {
                        Label(item.rawValue,systemImage:item.symbol)
                        Spacer()
                        if section == item && developing { Image(systemName:"checkmark").foregroundStyle(studioTint) }
                    }
                }.foregroundStyle(.primary)
            }
        }
    }

    private var toolList: some View {
        List {
            Section("局部调整") {
                Button("蒙版",systemImage:"circle.dashed") { openPhotoTool(.local) }
                Button("修复与仿制",systemImage:"bandage") { openPhotoTool(.heal) }
            }
            Section("画布") {
                ForEach(Tool.allCases,id:\.self) { item in
                    Button(item.rawValue,systemImage:item.symbol) { panel = nil; choose(item) }
                }
            }
            Section("图层") {
                Button("变换与蒙版",systemImage:"square.on.square") { panel = .transform }
                Button("效果与投影",systemImage:"shadow") { panel = .tune }
                Button("历史记录",systemImage:"clock.arrow.circlepath") { panel = .history }
                Button("离线命令",systemImage:"terminal") { openConsole() }
            }
        }.tint(.primary)
    }

    var historyPanel: some View {
        let states = model.past + [model.doc] + Array(model.future.reversed())
        return List(Array(states.indices.reversed()),id:\.self) { index in
            let delta = index-model.past.count
            Button {
                model.jump(delta)
                if developing && !model.doc.active.hasPhoto { switchMode(false) }
                maskIndex = 0
                panel = nil
            } label: {
                HStack {
                    Text("\(index+1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Text(states[index].lastAction).lineLimit(1)
                    Spacer()
                    if delta == 0 { Image(systemName:"checkmark").foregroundStyle(studioTint) }
                }.opacity(delta>0 ? 0.55 : 1)
            }.buttonStyle(.plain)
        }.scrollContentBackground(.hidden)
    }

    var filterDesk: some View {
        VStack(spacing:PhoneControls.spacing) {
            looksStrip.frame(maxHeight:.infinity)
            HStack {
                Button("保存预设",systemImage:"plus") { saveLook() }
                Spacer()
                Button("管理预设",systemImage:"swatchpalette") { panel = .presets }
                Spacer()
                Button("滤镜",systemImage:"camera.filters") { panel = .effects }
            }.font(.subheadline).buttonStyle(.glass).padding(.horizontal,14)
                .frame(height:PhoneControls.actions)
        }
    }

    private func toolIcon(_ tool:Tool) -> some View {
        Button {
            choose(tool)
        } label: {
            Image(systemName:tool.symbol).font(.title3)
                .frame(width:44,height:44).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(model.tool == tool && !developing ? studioTint : .primary)
        .accessibilityLabel(tool.rawValue)
        .accessibilityAddTraits(model.tool == tool ? .isSelected : [])
        .help(tool.rawValue)
    }

    var mobileLayerControls: some View {
        VStack(spacing:PhoneControls.spacing) {
            properties.frame(maxHeight:.infinity)
            HStack(spacing:12) {
                Button("所有工具",systemImage:"square.grid.2x2") { panel = .pro }
                    .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large)
                ScrollView(.horizontal) {
                    HStack(spacing:5) {
                        ForEach(Tool.allCases.filter { $0 != .crop },id:\.self) { item in toolIcon(item) }
                    }
                }.scrollIndicators(.hidden).contentMargins(.horizontal,8,for:.scrollContent)
                    .padding(.vertical,4).glassEffect()
            }.frame(height:PhoneControls.actions)
        }.padding(.horizontal,12)
    }

    var layerRail:some View {
        ScrollView {
            VStack(spacing:6) {
                ForEach(Tool.allCases,id:\.self) { item in toolIcon(item) }
                swatch
            }.padding(6)
        }.scrollIndicators(.hidden).frame(width:56)
            .glassEffect(.regular,in:.rect(cornerRadius:28))
    }

    func layerInspector(includeProperties:Bool) -> some View {
        VStack(spacing:6) {
            HStack {
                Button("工具",systemImage:"square.grid.2x2") { panel = .pro }.labelStyle(.iconOnly)
                choices(["图层","变换","历史"],selection:$inspector)
                layerActions
            }.padding(.horizontal,12).padding(.top,10)
            if includeProperties { properties }
            if inspector == 0 { layerPanel }
            if inspector == 1 { ScrollView { transformPanel } }
            if inspector == 2 { historyPanel }
        }.glassEffect(.regular,in:.rect(cornerRadius:30))
    }
}

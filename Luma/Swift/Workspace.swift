import SwiftUI
import UIKit

enum WorkspaceTab: String, CaseIterable {
    case adjust = "调整", filters = "滤镜", crop = "裁剪", tools = "工具"

    var symbol: String {
        switch self {
        case .adjust: "dial.medium"
        case .filters: "camera.filters"
        case .crop: "crop"
        case .tools: "wrench.and.screwdriver"
        }
    }
}

// A tab contributes its native safe content area. The editor lives above
// that area once, outside the pages UIKit switches between.
private struct PhoneTabs<Background: View, Editor: View>: View {
    @Binding var selection: WorkspaceTab
    let viewport: CGSize
    let background: Background
    @ViewBuilder let editor: (CGSize) -> Editor
    @State private var contentSize = CGSize.zero

    var body: some View {
        TabView(selection:$selection) {
            ForEach(WorkspaceTab.allCases,id:\.self) { tab in
                Tab(tab.rawValue,systemImage:tab.symbol,value:tab) {
                    Color.clear
                        .background { background }
                        .onGeometryChange(for:CGSize.self) { $0.size } action: { size in
                            // A newly mounted tab first reports the entire screen,
                            // before UIKit applies navigation and tab bar insets.
                            // Only accept measurements inside the navigation viewport.
                            guard size.width > 0, size.height > 0, size != contentSize,
                                  size.width <= viewport.width, size.height <= viewport.height else { return }
                            contentSize = size
                        }
                }
            }
        }
        .tabBarMinimizeBehavior(.never)
        .overlay(alignment:.top) {
            if contentSize != .zero {
                editor(contentSize)
                    .frame(width:contentSize.width,height:contentSize.height)
            }
        }
    }
}

enum PhoneControls {
    static let heading: CGFloat = 44
    static let dials: CGFloat = 66
    static let actions: CGFloat = 52
    static let spacing: CGFloat = 2
    static let height = heading + dials + actions + spacing * 2
}

extension Studio {
    var currentTab: WorkspaceTab {
        if !developing { return model.tool == .crop ? .crop : .tools }
        if section == .looks { return .filters }
        if section == .local || section == .heal { return .tools }
        return .adjust
    }

    func changeTab(_ tab: WorkspaceTab) {
        guard currentTab != tab else { return }
        if sliderActive { editEnd() }
        switch tab {
        case .adjust, .filters:
            switchMode(true)
            guard developing else { return }
            selectModule(tab == .filters ? .looks : lastAdjustment)
        case .crop:
            switchMode(false)
            choose(.crop)
        case .tools:
            switchMode(false)
            choose(.move)
        }
    }

    func openPhotoTool(_ item:DevelopSection) {
        if !developing { switchMode(true) }
        if developing { selectModule(item) }
    }

    var workspace: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 740 || proxy.size.width > proxy.size.height
            editorPage(wide:wide)
        }
        .tint(studioTint)
        .onChange(of:model.doc.size) { _,_ in pendingCrop = nil }
        .disabled(busy)
        .overlay { if busy && panel == nil { progressHUD } }
        .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } }),
               onDismiss: {
            let action = afterSheet
            afterSheet = nil
            action?()
        }) { inspectorSheet }
        .alert("Luma", isPresented: noticePresented(inSheet: false)) {
            Button("好",role:.cancel) { model.notice = nil }
        } message: { Text(model.notice ?? "") }
    }

    func noticePresented(inSheet: Bool) -> Binding<Bool> {
        Binding(get: { (panel != nil) == inSheet && model.notice != nil },
                set: { if !$0 { model.notice = nil } })
    }

    func dismissThen(_ action: @escaping () -> Void) {
        if panel == nil { action() }
        else { afterSheet = action; panel = nil }
    }

    var progressHUD: some View {
        ZStack {
            Color.black.opacity(0.16).ignoresSafeArea()
            HStack {
                ProgressView()
                Text(batchStatus.isEmpty ? "正在处理" : batchStatus)
            }
            .padding(.horizontal,24).padding(.vertical,18)
            .glassEffect(.regular, in: Capsule())
        }
    }

    private func editorPage(wide: Bool) -> some View {
        NavigationStack {
            GeometryReader { proxy in
                if wide || hidePanels {
                    ZStack {
                        backdrop
                        if hidePanels {
                            stage.overlay(alignment:.bottom) {
                                Button("显示工具",systemImage:"viewfinder") { toggleFocus() }
                                    .buttonStyle(.glass).padding()
                            }
                        } else {
                            landscapeEditor(proxy.size)
                        }
                    }
                    .frame(width:proxy.size.width,height:proxy.size.height)
                } else {
                    PhoneTabs(selection:Binding(get:{ currentTab },set:changeTab),
                              viewport:proxy.size,background:backdrop) { size in
                        phoneEditor(size)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { editorToolbar(wide:wide) }
            .toolbar(hidePanels ? .hidden : .visible,for:.navigationBar)
        }
    }

    // The ambient image is a small copy of the visible source. It never
    // participates in the artboard or in an export.
    private var backdrop: some View {
        GeometryReader { proxy in
            Color(white:0.045).overlay {
                if !neutralBackdrop && !hidePanels,
                   let source = model.doc.layers.reversed().first(where: { $0.visible && $0.hasPhoto && $0.opacity > 0 }),
                   let proof = PhotoCache.shared.render(source.ungraded, scale:0.04, thumbnail:true) {
                    proof.image.scaledToFill()
                        .frame(width:proxy.size.width,height:proxy.size.height)
                        .clipped()
                        .blur(radius: min(proxy.size.width,proxy.size.height)*0.07, opaque:true)
                        .saturation(0.35)
                        .overlay(.black.opacity(0.76))
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func phoneEditor(_ size: CGSize) -> some View {
        // Only opening an inspector can ask for more space. Never measure the
        // canvas from the intrinsic height of a particular tab's controls.
        let inspector = developing && currentTab != .filters && !quickAdjustments
        let height = inspector ? max(PhoneControls.height,
            min(expandedTools ? 450 : 300,size.height * (expandedTools ? 0.56 : 0.41))) : PhoneControls.height
        return VStack(spacing:10) {
            stage
                .overlay(alignment:.topTrailing) {
                    if developing && mobileHistogram { smallHistogram }
                }
                .overlay(alignment:.bottomTrailing) { zoomReset }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            ZStack {
                phoneControls
                    .id(currentTab)
                    .transition(.opacity)
            }
            .frame(maxWidth:.infinity)
            .frame(height:height)
            .animation(reduceMotion ? nil : .easeInOut(duration:0.20),value:currentTab)
        }
        .padding(.bottom,8)
        .animation(reduceMotion ? nil : .smooth(duration:0.26),value:height)
    }

    @ViewBuilder private var phoneControls: some View {
        if currentTab == .crop {
            phoneCropDesk
        } else if currentTab == .filters {
            filterDesk
        } else if developing {
            mobileAdjustments
        } else {
            mobileLayerControls
        }
    }

    private func landscapeEditor(_ size: CGSize) -> some View {
        let roomy = size.width >= 880 && size.height >= 580
        let tools = min(358,max(244,size.width * (roomy ? 0.305 : 0.36)))
        return HStack(spacing:12) {
            VStack(spacing:10) {
                stage.overlay(alignment:.bottomTrailing) { zoomReset }
                if !developing && size.width >= 830 && model.tool != .crop {
                    properties.glassEffect(.regular,in:.rect(cornerRadius:28))
                } else if developing && roomy && section != .looks {
                    looksStrip.padding(.horizontal,12)
                        .glassEffect(.regular,in:.rect(cornerRadius:28))
                }
            }
            if currentTab == .crop {
                ScrollView { cropDesk }.frame(width:tools)
            } else if developing {
                adjustmentInspector(tall:roomy)
                    .frame(width:tools)
                if size.width >= 725 { sectionRail }
            } else {
                layerInspector(includeProperties:size.width < 830)
                    .frame(width:max(264,tools))
                if size.width >= 725 { layerRail }
            }
        }.padding(.horizontal,12).padding(.vertical,8)
    }

    @ViewBuilder private var zoomReset: some View {
        if abs(model.zoom-1)>0.01 || model.pan != .zero {
            Button { model.fit() } label: {
                Label("\(Int(model.zoom*100))%",systemImage:"viewfinder")
                    .font(.caption.monospacedDigit())
            }.buttonStyle(.glass).padding(8).accessibilityLabel("适合屏幕")
        }
    }

    func toggleFocus() {
        withAnimation(reduceMotion ? nil : .snappy) { hidePanels.toggle() }
    }

    @ToolbarContentBuilder private func editorToolbar(wide:Bool) -> some ToolbarContent {
        ToolbarItem(placement:.topBarLeading) {
            Menu {
                documentMenu
            } label: {
                HStack(spacing:5) {
                    if wide { Image(systemName:"folder") }
                    Text(model.doc.name).font(.subheadline.weight(.semibold))
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth:wide ? 128 : 66)
                    Image(systemName:"chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }.lineLimit(1)
            }.tint(.primary).accessibilityLabel("文件，"+model.doc.name)
        }
        ToolbarItem(placement:.topBarLeading) {
            Button("图层",systemImage:"square.3.layers.3d") {
                if wide && !developing && model.tool != .crop { inspector = 0 }
                else { panel = .layers }
            }.tint(.primary)
        }
        if wide {
            ToolbarItem(placement:.principal) {
                Picker("工作区",selection:Binding(get:{ currentTab },set:changeTab)) {
                    ForEach(WorkspaceTab.allCases,id:\.self) { tab in
                        Image(systemName:tab.symbol).accessibilityLabel(tab.rawValue).tag(tab)
                    }
                }.pickerStyle(.segmented).frame(width:182)
            }
        }
        ToolbarItemGroup(placement:.topBarTrailing) {
            Button("撤销",systemImage:"arrow.uturn.backward") { navigateHistory(false) }
                .disabled(model.past.isEmpty).tint(.primary)
            if wide {
                Button("重做",systemImage:"arrow.uturn.forward") { navigateHistory(true) }
                    .disabled(model.future.isEmpty).tint(.primary)
            }
            if developing || !wide {
                Button("对比原片",systemImage:"rectangle.split.2x1") {
                    compare.toggle()
                    if compare { split = 0.5; model.fit(); eyedropper = false }
                }.disabled(!developing).tint(compare ? studioTint : .primary).accessibilityValue(compare ? "开启" : "关闭")
            }
        }
        ToolbarSpacer(.fixed,placement:.topBarTrailing)
        ToolbarItem(placement:.topBarTrailing) {
            Menu {
                Button("导出照片",systemImage:"photo") { syncing = false; panel = .output }
                Button("批量同步调色",systemImage:"square.stack") { syncing = true; panel = .output }
                Divider()
                Button("快速导出 PNG",systemImage:"square.and.arrow.up") { export(.png) }
                Button("快速导出 JPEG",systemImage:"square.and.arrow.up") { export(.jpeg) }
                Button("保存分层工程",systemImage:"folder") { export(.json) }
            } label: { Label("导出",systemImage:"square.and.arrow.up") }
            .tint(.primary)
        }
    }

    @ViewBuilder private var documentMenu: some View {
        Section("\(Int(model.doc.size.width)) × \(Int(model.doc.size.height)) px") {
            Button("打开照片",systemImage:"photo") { importingLayer = false; showPhotos = true }
            Button("打开 RAW",systemImage:"camera.aperture") { requestRaw() }
            Button("打开工程",systemImage:"folder") { openingRaw = false; showFiles = true }
            Button("置入照片",systemImage:"photo.badge.plus") { importingLayer = true; showPhotos = true }
            Button("新建画布",systemImage:"plus.square") { panel = .size }
        }
        Section {
            Button("重做",systemImage:"arrow.uturn.forward") { navigateHistory(true) }.disabled(model.future.isEmpty)
            Button("历史记录",systemImage:"clock.arrow.circlepath") { panel = .history }
            Button("离线命令",systemImage:"terminal") { openConsole() }
            Button("图像滤镜",systemImage:"camera.filters") { panel = .effects }
            Button("工作区工具",systemImage:"square.grid.2x2") { panel = developing ? .modules : .pro }
            Button("适合屏幕",systemImage:"arrow.up.left.and.arrow.down.right") { model.fit() }
            Button("专注画布",systemImage:"viewfinder") { toggleFocus() }
            Toggle("中性背景",systemImage:"circle.lefthalf.filled",isOn:$neutralBackdrop)
        }
        Menu("示例",systemImage:"mountain.2") {
            Button("山谷晨雾") { model.replace(.summit()); switchMode(true) }
            Button("旅行海报") { model.replace(.alpine()); switchMode(false) }
        }
    }
}

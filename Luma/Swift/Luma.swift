import SwiftUI
import Foundation
#if os(iOS)
import PhotosUI
import UniformTypeIdentifiers
#endif

@main
struct Luma: App {
    var body: some Scene {
        WindowGroup { Studio().preferredColorScheme(.dark) }
        #if os(iOS)
        .commands { WorkbenchCommands() }
        #endif
    }
}

enum Panel { case file, layers, color, text, effects, size, pro, terminal, tune, history, transform }

struct Studio: View {
    @State var model = Editor()
    @State var panel: Panel?
    @State var textValue = ""
    @State var textSize: CGFloat = 88
    @State var editingText = false
    @State var position: CGPoint?
    @State var draft: Stroke?
    @State var translation = CGSize.zero
    @State var dragBox: Region?
    @State var inspector = 1
    @State var channel = 0
    @State var selectedPoint = 2
    @State var trackingPoint: Int?
    @State var compare = false
    @State var hidePanels = false
    @State var recipe = "-modulate 108,118,100 -unsharp 0x1"
    @State var engine = 0
    @State var effectIndex = 0
    @State var strength = 30.0
    @State var factor = 0.5
    @State var recent: [String] = []
    @State var transcript = ""
    @State var sliderActive = false
    @State var pinch: CGFloat = 1
    @State var effect = Filter.brightness
    @State var amount = 20.0
    @State var busy = false
    @State var beforeOpacity: Project?
    #if os(iOS)
    @State var batchPhotos: [PhotosPickerItem] = []
    @State var showBatch = false
    @State var chooseDestination = false
    @State var batchStatus = ""
    @State var previewImage: UIImage?
    @State var photo: PhotosPickerItem?
    @State var importingLayer = false
    @State var showPhotos = false
    @State var showFiles = false
    @State var output: OutputFile?
    @State var exporting = false
    @State var restored = false
    @State var exportType = UTType.png
    @State var rgbChoice = Color.white
    #endif

    var body: some View {
        #if os(iOS)
        workspace
            .focusedSceneValue(\.lumaAction, dispatch)
            .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images)
            .photosPicker(isPresented:$showBatch,selection:$batchPhotos,maxSelectionCount:32,matching:.images)
            .onChange(of:batchPhotos) { _, items in
                if !items.isEmpty { chooseDestination = true }
            }
            .fileImporter(isPresented:$chooseDestination, allowedContentTypes:[.folder]) { result in
                if case .success(let folder) = result { runBatch(folder) }
                else { batchPhotos = [] }
            }
            .onChange(of: photo) { _, item in
                if let item { loadPhoto(item) }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.data]) { result in
                openFile(result)
            }
            .fileExporter(isPresented: $exporting, document: output,
                          contentType: exportType, defaultFilename: model.doc.name) { result in
                if case .failure(let error) = result { model.notice = error.localizedDescription }
                output = nil
            }
            .task { restore() }
            .task(id: model.revision) {
                guard restored, model.revision > 0 else { return }
                do {
                    try await Task.sleep(for: .milliseconds(500))
                    try await Storage.shared.save(model.doc)
                } catch is CancellationError {} catch { model.notice = "自动存储失败，请导出工程" }
            }
        #else
        workspace
        #endif
    }

    var workspace: some View {
        ZStack {
            LinearGradient(colors: [rgb(0x29283a),rgb(0x14141b),rgb(0x101116),rgb(0x212032)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            GeometryReader { geometry in
                let landscape = geometry.size.width > geometry.size.height
                let wide = geometry.size.width >= 810 && geometry.size.height >= 510
                let short = landscape && geometry.size.height < 510
                VStack(spacing: short ? 3 : 9) {
                    header
                    HStack(spacing: 10) {
                        VStack(spacing: 6) {
                            if wide && !hidePanels && inspector != 1 { properties }
                            if panel == .tune {
                                if landscape {
                                    stage.padding(.trailing,max(0,min(320,geometry.size.width*0.47)-(wide ? 303 : 104)))
                                } else {
                                    stage.frame(height:max(80,geometry.size.height*0.45-86))
                                    Spacer()
                                }
                            } else { stage }
                            if !short { info }
                            if !wide && !short && panel != .tune { properties }
                        }
                        if wide && !hidePanels {
                            toolRail
                            inspectorPanel.frame(width:geometry.size.width>980 ? 320 : 279)
                                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
                        } else if landscape && !wide {
                            compactRail
                        }
                    }
                    if !wide && !landscape { dock }
                    if short && landscape { properties }
                }
                .padding(.horizontal, wide ? 14 : 10)
                .padding(.vertical, short ? 2 : 9)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .disabled(busy)
                if let panel {
                    overlay(panel, size: geometry.size)
                }
            }
            if busy {
                Color.black.opacity(0.3).ignoresSafeArea()
                VStack {
                    ProgressView()
                    #if os(iOS)
                    if !batchStatus.isEmpty { Text(batchStatus).font(.caption) }
                    #endif
                }.padding(28).glassEffect(.regular, in: Capsule())
            }
            if let note = model.notice {
                Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { model.notice = nil }
                VStack(spacing: 20) {
                    Text(note).multilineTextAlignment(.center)
                    Button("知道了") { model.notice = nil }.buttonStyle(.glassProminent)
                }.padding(24).frame(maxWidth: 310)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28))
            }
        }
        .tint(violet)
        .foregroundStyle(.white)
    }

    func icon(_ name: String, _ title: String, disabled: Bool = false,
              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Glyph(name: name).font(.system(size: 18,weight: .medium))
                .frame(width: 42, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .disabled(disabled).opacity(disabled ? 0.34 : 1)
    }

    func openConsole() {
        if model.doc.active.kind == .ink && model.doc.active.strokes.isEmpty,
           let i = model.doc.layers.lastIndex(where: { ($0.kind == .alpine || $0.kind == .photo) && $0.visible }) {
            model.doc.index = i
        }
        transcript = ""
        panel = .terminal
    }

    var header: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button { panel = .file } label: {
                    HStack(spacing: 5) {
                        Glyph(name:"square.stack.3d.up.fill").foregroundStyle(violet)
                        Text(model.doc.name).lineLimit(1).font(.system(size: 16,weight:.semibold))
                        Image(systemName: "chevron.down").font(.caption2).opacity(0.7)
                    }
                    .padding(.horizontal, 9).frame(height: 44).contentShape(Capsule())
                }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: Capsule())
                Spacer(minLength: 0)
                icon("slider.horizontal.3","曲线调色") { openGrading() }
                    .glassEffect(.regular.interactive(),in:Circle())
                icon("terminal","命令面板") { openConsole() }
                    .glassEffect(.regular.interactive(),in:Circle())
                HStack(spacing: 0) {
                    icon("arrow.uturn.backward","撤销", disabled:model.past.isEmpty) { model.undo() }
                    icon("arrow.uturn.forward","重做", disabled:model.future.isEmpty) { model.undo(true) }
                }.padding(.horizontal, 3).glassEffect(.regular, in: Capsule())
                #if os(iOS)
                Menu {
                    Button("导出 PNG") { export(.png) }
                    Button("导出 JPEG") { export(.jpeg) }
                    Button("保存分层工程") { export(.json) }
                } label: {
                    Image(systemName: "square.and.arrow.up").frame(width: 44,height: 44)
                        .foregroundStyle(.white)
                }.glassEffect(.regular.tint(violet.opacity(0.7)).interactive(), in: Circle())
                .accessibilityLabel("导出")
                #else
                icon("square.and.arrow.up","导出") { model.notice = "图片和工程导出需要 iOS 文件选择器。" }
                    .glassEffect(.regular.tint(violet.opacity(0.7)).interactive(), in: Circle())
                #endif
            }
        }
    }

    var info: some View {
        HStack(spacing: 8) {
            Text("\(Int(model.doc.size.width)) × \(Int(model.doc.size.height)) px")
            Text("·")
            Text(model.doc.active.name).lineLimit(1)
            Spacer()
            Button { model.fit() } label: {
                HStack(spacing: 6) {
                    Glyph(name:"viewfinder")
                    Text("\(Int(model.zoom * 100))%")
                }.frame(height: 30)
            }.buttonStyle(.plain).accessibilityLabel("适合屏幕")
        }
        .font(.system(size: 12,weight:.medium)).monospacedDigit()
        .foregroundStyle(.white.opacity(0.64)).padding(.horizontal, 9)
    }

    var stage: some View {
        GeometryReader { proxy in
            let fit = min((proxy.size.width-8)/model.doc.size.width, (proxy.size.height-8)/model.doc.size.height)
            let scale = max(0.001,fit*model.zoom*pinch)
            let size = CGSize(width: model.doc.size.width*scale,height: model.doc.size.height*scale)
            let center = CGPoint(x: proxy.size.width/2+model.pan.width, y: proxy.size.height/2+model.pan.height)
            let origin = CGPoint(x: center.x-size.width/2, y: center.y-size.height/2)
            ZStack {
                Color.clear
                Artboard(project:model.doc, scale:scale, draft:draft,
                         translation: model.tool == .move ? translation : .zero)
                    .background(Checker())
                    .shadow(color:.black.opacity(0.48),radius:14,y:7)
                    .overlay {
                        if let rect = dragBox ?? model.selection {
                            rect.path(scale).stroke(.black,lineWidth:2)
                            rect.path(scale).stroke(.white,style: StrokeStyle(lineWidth:1.5,dash:[5,4]))
                        }
                    }
                    .offset(model.pan)
                    .offset(model.tool == .hand ? translation : .zero)
            }
            .frame(width:proxy.size.width,height:proxy.size.height)
            .clipped().contentShape(Rectangle())
            .gesture(drag(scale:scale, origin:origin))
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    draft = nil
                    translation = .zero
                    pinch = max(0.3,min(8,model.zoom*value.magnification))/model.zoom
                }.onEnded { _ in
                    model.zoom *= pinch
                    pinch = 1
                })
        }
    }

    func drag(scale: CGFloat, origin: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard pinch == 1 else { return }
                let start = point(value.startLocation,origin,scale)
                let p = point(value.location,origin,scale)
                switch model.tool {
                case .hand: translation = value.translation
                case .move:
                    if model.doc.active.editable { translation = value.translation }
                case .brush, .eraser:
                    guard model.doc.active.editable, model.doc.frame.contains(start) else { return }
                    if draft == nil {
                        draft = Stroke(points:[start],color:model.color,width:model.width,opacity:model.opacity,
                                       erased:model.tool == .eraser, clip:model.selection)
                    }
                    if p != draft?.points.last { draft?.points.append(p) }
                case .lasso:
                    let q = CGPoint(x:min(model.doc.size.width,max(0,p.x)),y:min(model.doc.size.height,max(0,p.y)))
                    if dragBox == nil { dragBox = Region(bounds:CGRect(origin:q,size:.zero)) }
                    dragBox?.points.append(q)
                    if let box = dragBox?.bounds { dragBox?.bounds = box.union(CGRect(origin:q,size:.zero)) }
                case .crop, .select, .shape, .gradient:
                    let box = CGRect(x:min(start.x,p.x), y:min(start.y,p.y),width:abs(start.x-p.x),height:abs(start.y-p.y))
                    let area = box.intersection(model.doc.frame)
                    dragBox = area.isEmpty ? nil : Region(bounds:area)
                default: break
                }
            }
            .onEnded { value in
                defer { translation = .zero; draft = nil; dragBox = nil }
                guard pinch == 1 else { return }
                switch model.tool {
                case .brush, .eraser, .move:
                    guard model.doc.active.editable else { model.notice = "请先显示并解锁当前图层"; return }
                    if let draft {
                        model.checkpoint()
                        model.doc.active.strokes.append(draft)
                    } else if model.tool == .move && translation != .zero {
                        model.checkpoint()
                        model.doc.active.translate(CGSize(width:translation.width/scale,height:translation.height/scale))
                    }
                case .select, .crop: model.selection = dragBox
                case .lasso: model.selection = (dragBox?.points.count ?? 0) > 2 ? dragBox : nil
                case .mask: model.makeMask()
                case .shape, .gradient:
                    if let box = dragBox?.bounds, box.width > 1 && box.height > 1 {
                        model.add(Layer(name:model.tool.rawValue,kind:model.tool == .shape ? .shape : .gradient,
                                        bounds:box,color:model.color,second:model.secondary,oval:model.oval,maskRegion:model.selection))
                    }
                case .hand:
                    model.pan.width += translation.width
                    model.pan.height += translation.height
                case .type:
                    let p = point(value.location,origin,scale)
                    if model.doc.frame.contains(p) { showText(at:p) }
                case .adjust: panel = .effects
                }
            }
    }

    func point(_ p: CGPoint, _ origin: CGPoint, _ scale: CGFloat) -> CGPoint {
        CGPoint(x:(p.x-origin.x)/scale,y:(p.y-origin.y)/scale)
    }
}

struct Checker: View {
    var body: some View {
        Canvas { ctx, size in
            var squares = Path()
            let d: CGFloat = max(10,max(size.width,size.height)/80)
            for y in 0...Int(size.height/d) {
                for x in 0...Int(size.width/d) where (x+y)%2 == 0 {
                    squares.addRect(CGRect(x:CGFloat(x)*d,y:CGFloat(y)*d,width:d,height:d))
                }
            }
            ctx.fill(squares,with:.color(rgb(0x44444b)))
        }.background(rgb(0x35353c))
    }
}

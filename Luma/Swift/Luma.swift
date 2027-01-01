import SwiftUI
import Foundation
import PhotosUI
import UniformTypeIdentifiers

@main
struct Luma: App {
    var body: some Scene {
        WindowGroup { Studio().preferredColorScheme(.dark) }
        .commands { WorkbenchCommands() }
    }
}

enum Panel: String, Identifiable { var id: String { rawValue }
    case modules, presets, output, layers, color, text, effects, size, pro, terminal, tune, history, transform, rename }

struct Studio: View {
    @Namespace var glassIDs
    @State var lastAdjustment = DevelopSection.light
    @State var adjustment = PhotoDial.exposure
    @State var geometryDial = PhotoDial.straighten
    @State var enteringNumber = false
    @State var numberString = ""
    @State var afterSheet: (() -> Void)?
    @AppStorage("neutralBackdrop") var neutralBackdrop = false
    @AppStorage("showScope") var showScope = true
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var model = Editor()
    @State var developing = true
    @State var expandedTools = false
    @State var mobileHistogram = false
    @State var primary = 0
    @State var focusGuide = true
    @State var showGrid = true
    @State var versionName = ""
    @State var rawTuning = RawTuning()
    @State var outputSettings = OutputSettings()
    @State var syncing = false
    @State var openingRaw = false
    @State var section = DevelopSection.light
    @State var currentBand = 1
    @State var wheel = 0
    @State var split: CGFloat = 0.5
    @State var maskIndex = 0
    @State var maskDrag = false
    @State var subtract = false
    @State var brushRadius = 0.06
    @State var savedLooks: [Look] = []
    @State var lookAdjustment: LookAdjustment?
    @State var copiedGrade: Grade?
    @State var renameValue = ""
    @State var showOverlay = true
    @State var cropAspect: CGFloat = 0
    @State var pendingCrop: CGRect?
    @State var eyedropper = false
    @State var sampled: PixelSample?
    @State var clipWarning = false
    @State var sampleAnchor: CGPoint?
    @State var choosingAnchor = true
    @State var stamping = false
    @State var healing = true
    @State var healingRadius = 0.04
    @State var healingOpacity = 1.0
    @State var healingSoftness = 0.45
    @State var nextLook = 1
    @State var movingOrigin = false
    @State var movingEnd = false
    @State var previousDab: CGPoint?
    @State var panel: Panel?
    @State var textValue = ""
    @State var textSize: CGFloat = 88
    @State var editingText = false
    @State var position: CGPoint?
    @State var draft: Stroke?
    @State var translation = CGSize.zero
    @State var dragBox: Region?
    @State var inspector = 0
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

    var body: some View {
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
                if openingRaw {
                    openingRaw = false
                    if case .success(let file) = result { developRaw(file) }
                } else { openFile(result) }
            }
            .fileExporter(isPresented: $exporting, document: output,
                          contentType: exportType, defaultFilename: model.doc.name) { result in
                if case .failure(let error) = result { model.notice = error.localizedDescription }
                output = nil
            }
            .task {
                restore()
                #if targetEnvironment(simulator)
                await configureSimulatorScene()
                #endif
            }
            .task(id: model.revision) {
                guard restored, model.revision > 0 else { return }
                do {
                    try await Task.sleep(for: .milliseconds(500))
                    try await Storage.shared.save(model.doc)
                } catch is CancellationError {} catch { model.notice = "自动存储失败，请导出工程" }
            }
    }

    func icon(_ name: String, _ title: String, disabled: Bool = false,
              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 18,weight: .medium))
                .frame(width: 42, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .disabled(disabled).opacity(disabled ? 0.34 : 1)
    }

    func openConsole() {
        if model.doc.active.kind == .ink && model.doc.active.strokes.isEmpty,
           let i = model.doc.layers.lastIndex(where: { $0.hasPhoto && $0.visible }) {
            model.doc.index = i
        }
        transcript = ""
        panel = .terminal
    }

    var quickProof:Bool { sliderActive || trackingPoint != nil || maskDrag || stamping }

    var displayDoc: Project { model.doc }

    var stage: some View {
        GeometryReader { proxy in
            let fit = min((proxy.size.width-8)/model.doc.size.width, (proxy.size.height-8)/model.doc.size.height)
            let scale = max(0.001,fit*model.zoom*pinch)
            let size = CGSize(width: model.doc.size.width*scale,height: model.doc.size.height*scale)
            let center = CGPoint(x: proxy.size.width/2+model.pan.width, y: proxy.size.height/2+model.pan.height)
            let origin = CGPoint(x: center.x-size.width/2, y: center.y-size.height/2)
            ZStack {
                Color.clear
                Artboard(project:displayDoc, scale:scale, draft:draft,
                         translation: model.tool == .move ? translation : .zero,
                         fast:quickProof,warnings:developing && clipWarning && !compare)
                    #if targetEnvironment(simulator)
                    .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame in
                        TabTrace.event("canvas \(frame)")
                    }
                    .onDisappear { TabTrace.event("unmounted") }
                    #endif
                    .background(Checker())
                    .overlay { stageOverlay(scale:scale,size:size) }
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
                if developing && compare {
                    split = min(0.98,max(0.02,p.x/model.doc.size.width))
                    return
                }
                if developing && eyedropper { return }
                if developing && section == .focus { placeFocus(p); return }
                if developing && section == .heal {
                    if model.doc.active.editable { paintRepair(p) }
                    return
                }
                if developing && section == .local && !compare && model.doc.active.editable {
                    movePin(start:start,current:p)
                    return
                }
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
                case .crop:
                    let box = cropLayout.dragging(cropBounds,from:start,to:p,reach:22/scale)
                    dragBox = Region(bounds:box)
                case .select, .shape, .gradient:
                    let box = drawRect(start,p)
                    let area = box.intersection(model.doc.frame)
                    dragBox = area.isEmpty ? nil : Region(bounds:area)
                default: break
                }
            }
            .onEnded { value in
                defer { translation = .zero; draft = nil; dragBox = nil }
                if developing && compare { return }
                if developing && section == .focus { if sliderActive { editEnd() }; return }
                if developing && eyedropper && pinch == 1 {
                    readColor(point(value.location,origin,scale))
                    return
                }
                if developing && section == .heal {
                    if stamping { model.revision += 1 }
                    if sampleAnchor != nil { choosingAnchor = false }
                    stamping = false
                    return
                }
                if maskDrag { maskDrag = false; model.revision += 1; return }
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
                case .crop:
                    if let box = dragBox?.bounds { pendingCrop = box }
                case .select: model.selection = dragBox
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

import SwiftUI
import Foundation

enum DevelopSection: String, CaseIterable {
    case light = "光线", curve = "曲线", color = "颜色", mixer = "混色", wheels = "分级"
    case effects = "效果", detail = "细节", optics = "几何"
    case local = "蒙版", heal = "修复", looks = "预设", versions = "版本", raw = "RAW"
    case profile = "配置", calibration = "校准", focus = "虚化"
    var symbol:String {
        switch self {
        case .light: return "sun.max"
        case .curve: return "chart.xyaxis.line"
        case .color: return "drop"
        case .mixer: return "slider.vertical.3"
        case .wheels: return "circle.hexagongrid"
        case .heal: return "bandage"
        case .local: return "circle.dashed"
        case .looks: return "square.on.square"
        case .detail: return "triangle"
        case .optics: return "perspective"
        case .versions: return "clock.arrow.circlepath"
        case .profile: return "swatchpalette"
        case .calibration: return "slider.horizontal.3"
        case .focus: return "scope"
        case .raw: return "camera.aperture"
        case .effects: return "camera.filters"
        }
    }
}

extension Studio {
    func switchMode(_ toDevelop:Bool) {
        if toDevelop {
            selectPhoto()
            guard model.doc.active.hasPhoto else { model.notice = "先选择一个照片图层"; return }
        }
        developing = toDevelop
        if toDevelop {
            rawTuning = model.doc.active.raw?.tuning ?? RawTuning()
            if section == .raw && model.doc.active.raw == nil { section = .light }
        }
        eyedropper = false
        sampled = nil
        clipWarning = false
        panel = nil
        inspector = 0
        model.tool = toDevelop ? .hand : .move
        compare = false
        hidePanels = false
        sliderActive = false
        maskDrag = false
        maskIndex = 0
        sampleAnchor = nil
    }

    func navigateHistory(_ redo:Bool) {
        model.undo(redo)
        maskIndex = 0
        if section == .raw { rawTuning = model.doc.active.raw?.tuning ?? RawTuning() }
        if !model.doc.active.hasPhoto && developing { selectPhoto() }
        if !model.doc.active.hasPhoto { switchMode(false) }
    }

    func resetSection() {
        guard model.doc.active.editable else { return }
        model.checkpoint("重置"+section.rawValue)
        var grade = model.doc.active.grade
        switch section {
        case .light:
            grade.exposure = 0; grade.highlights = 0; grade.shadows = 0
            grade.whites = 0; grade.blacks = 0; grade.mix.contrast = 0
        case .color:
            grade.tint = 0; grade.warmth = 0; grade.mix.saturation = 0; grade.mix.vibrance = 0
        case .curve: grade.curves = Grade().curves
        case .mixer: grade.mix.bands = Mixer().bands
        case .wheels: grade.mix.wheels = Mixer().wheels
        case .profile: grade.rendering.profile = .standard; grade.rendering.amount = 1
        case .calibration: grade.rendering.primaries = ColorRendering().primaries; grade.rendering.shadowTint = 0
        case .focus: grade.focusSettings = nil
        case .detail:
            var detail = DetailSettings()
            detail.texture = grade.detail.texture
            detail.clarity = grade.detail.clarity
            detail.dehaze = grade.detail.dehaze
            grade.detail = detail
        case .optics: grade.opticalSettings = nil
        case .effects:
            grade.detail.texture = 0; grade.detail.clarity = 0; grade.detail.dehaze = 0
            grade.mix.grain = 0; grade.mix.vignette = 0; grade.mix.fade = 0
        default: break
        }
        model.doc.active.grade = grade
    }

    func editStart(_ label:String) {
        if !sliderActive { model.checkpoint(label); sliderActive = true }
    }
    func editEnd() { sliderActive = false; model.revision += 1 }

    func level(_ title:String,_ key:WritableKeyPath<Grade,Double>,range:ClosedRange<Double> = -1...1,
               colors:[Color] = []) -> some View {
        FineSlider(label:title,value:model.doc.active.grade[keyPath:key],range:range,colors:colors,
                   changed:{ v in
            editStart(title)
            model.doc.active.grade[keyPath:key] = v
        },ended:editEnd)
    }

    var lightTools:some View {
        VStack(spacing:5) {
            if clipWarning && !compare {
                Text("红色表示高光溢出，蓝色表示暗部堵塞").font(.caption).foregroundStyle(studioTint)
            }
            level("曝光",\.exposure,range:-4...4)
            level("对比度",\.mix.contrast)
            level("高光",\.highlights)
            level("阴影",\.shadows)
            level("白色色阶",\.whites)
            level("黑色色阶",\.blacks)
        }
    }

    var colorTools:some View {
        VStack(spacing:7) {
            dropperControl
            level("色温",\.warmth,colors:[rgb(0x4295ff),rgb(0xffd756)])
            level("色调",\.tint,colors:[rgb(0x6ad26f),rgb(0xe567e0)])
            level("自然饱和度",\.mix.vibrance,colors:[rgb(0x54545b),rgb(0x51bffc)])
            level("饱和度",\.mix.saturation,colors:[.gray,rgb(0xff6167)])
            Divider()
            mixerTools
        }
    }

    var effectTools:some View {
        VStack(spacing:7) {
            level("纹理",\.detail.texture)
            level("清晰度",\.detail.clarity)
            level("去雾",\.detail.dehaze)
            Divider()
            level("暗角",\.mix.vignette)
            level("褪色",\.mix.fade,range:0...1)
            level("颗粒",\.mix.grain,range:0...1)
            line("ImageMagick 滤镜","slider.horizontal.3") { panel = .effects }
            line("CImg 降噪与锐化","terminal") { engine = 1; openConsole() }
        }
    }
}

struct FineSlider:View {
    let label:String
    let value:Double
    var range:ClosedRange<Double> = -1...1
    var colors:[Color] = []
    let changed:(Double)->Void
    let ended:()->Void
    var formatter: ((Double)->String)? = nil


    @State private var editing = false

    private var readout: String {
        if let formatter { return formatter(value) }
        if range.upperBound == 4 { return String(format:"%+.2f EV",value) }
        let n = Int((value*100).rounded())
        return n > 0 && range.lowerBound < 0 ? "+\(n)" : "\(n)"
    }

    var body: some View {
        VStack(spacing:0) {
            HStack {
                Text(label).font(.subheadline.weight(.medium))
                Spacer()
                if colors.count > 1 {
                    Capsule().fill(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing))
                        .frame(width:42,height:5)
                }
                Text(readout)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(editing || value != 0 ? studioTint : Color.secondary)
                    .contentTransition(.numericText(value:value))
                    .onTapGesture(count:2,perform:reset)
            }
            Slider(value:Binding(get:{ value },set:{ changed($0) }),in:range,step:0.01,
                   onEditingChanged:{ active in
                editing = active
                if !active { ended() }
            })
            .tint(editing ? studioTint : .primary)
            .accessibilityLabel(label).accessibilityValue(readout)
            .accessibilityAction(named:Text("重置")) { reset() }
            .simultaneousGesture(TapGesture(count:2).onEnded { reset() })
        }
    }

    private func reset() {
        changed(max(0,range.lowerBound))
        ended()
    }
}

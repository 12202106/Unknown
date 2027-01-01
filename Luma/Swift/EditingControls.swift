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

enum PhotoDial: String, CaseIterable {
    case exposure = "曝光", contrast = "对比度", highlights = "高光", shadows = "阴影"
    case whites = "白色色阶", blacks = "黑色色阶", brightness = "自然饱和度"
    case saturation = "饱和度", warmth = "色温", tint = "色调"
    case texture = "纹理", clarity = "清晰度", dehaze = "去雾", vignette = "暗角"
    case sharpen = "锐化", noise = "明亮度降噪", chroma = "颜色降噪"
    case straighten = "拉直", vertical = "垂直透视", horizontal = "水平透视"

    static let crop: [Self] = [.straighten,.vertical,.horizontal]
    static let photo = allCases.filter { !crop.contains($0) }

    var section: DevelopSection {
        switch self {
        case .exposure,.contrast,.highlights,.shadows,.whites,.blacks: .light
        case .brightness,.saturation,.warmth,.tint: .color
        case .texture,.clarity,.dehaze,.vignette: .effects
        case .sharpen,.noise,.chroma: .detail
        case .straighten,.vertical,.horizontal: .optics
        }
    }

    var symbol: String {
        switch self {
        case .exposure: "plusminus"
        case .contrast: "circle.lefthalf.filled"
        case .highlights: "sun.max"
        case .shadows: "moon.fill"
        case .whites: "circle.fill"
        case .blacks: "circle"
        case .brightness: "paintpalette"
        case .saturation: "drop.fill"
        case .warmth: "thermometer.medium"
        case .tint: "eyedropper.halffull"
        case .texture: "square.grid.3x3"
        case .clarity: "camera.aperture"
        case .dehaze: "cloud.fog"
        case .vignette: "circle.dotted"
        case .sharpen: "triangle"
        case .noise: "waveform"
        case .chroma: "circle.hexagongrid"
        case .straighten: "level"
        case .vertical: "perspective"
        case .horizontal: "perspective"
        }
    }

    var key: WritableKeyPath<Grade,Double> {
        switch self {
        case .exposure: \.exposure
        case .contrast: \.mix.contrast
        case .highlights: \.highlights
        case .shadows: \.shadows
        case .whites: \.whites
        case .blacks: \.blacks
        case .brightness: \.mix.vibrance
        case .saturation: \.mix.saturation
        case .warmth: \.warmth
        case .tint: \.tint
        case .texture: \.detail.texture
        case .clarity: \.detail.clarity
        case .dehaze: \.detail.dehaze
        case .vignette: \.mix.vignette
        case .sharpen: \.detail.sharpen
        case .noise: \.detail.noise
        case .chroma: \.detail.chroma
        case .straighten: \.lens.angle
        case .vertical: \.lens.vertical
        case .horizontal: \.lens.horizontal
        }
    }

    var ticks: ClosedRange<Int> {
        switch self {
        case .straighten: -150...150
        case .exposure: -80...80
        case .sharpen,.chroma,.noise: 0...100
        default: -100...100
        }
    }

    var units: Double { self == .straighten ? 15 : self == .exposure ? 1 : 100 }
    var steps: Double { self == .straighten ? 150 : self == .exposure ? 20 : 100 }

    func number(_ value:Double) -> String {
        String(format: self == .exposure ? "%.2f" : self == .straighten ? "%.1f" : "%.0f",value * units)
    }
    func display(_ value:Double) -> String {
        (value > 0 ? "+" : "") + number(value) + (self == .straighten ? "°" : self == .exposure ? " EV" : "")
    }
    func input(_ text:String) -> Double? {
        guard let v = Double(text.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:",",with:".").replacingOccurrences(of:"−",with:"-")),v.isFinite else { return nil }
        return min(Double(ticks.upperBound)/steps,max(Double(ticks.lowerBound)/steps,v/units))
    }
}

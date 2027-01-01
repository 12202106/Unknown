import SwiftUI
import Foundation

let studioTint = Color(red: 1, green: 0.79, blue: 0.35)
let palette: [UInt32] = [0xff725e, 0xffb64f, 0xffea97, 0x59e1ba, 0x53bcfe, 0x8471fc, 0xe480ed, 0xfff3d5, 0xffffff, 0x12142a]

func rgb(_ value: UInt32) -> Color {
    Color(red: Double((value >> 16) & 255)/255,
          green: Double((value >> 8) & 255)/255,
          blue: Double(value & 255)/255)
}

enum Tool: String, CaseIterable {
    case move = "移动", select = "选区", brush = "画笔", eraser = "橡皮擦"
    case type = "文字", crop = "裁剪", adjust = "调整", hand = "抓手"
    case lasso = "套索", gradient = "渐变", shape = "形状", mask = "蒙版"
    var symbol: String {
        switch self {
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .select: return "rectangle.dashed"
        case .brush: return "paintbrush.pointed.fill"
        case .eraser: return "eraser.fill"
        case .type: return "textformat"
        case .crop: return "crop"
        case .adjust: return "slider.horizontal.3"
        case .hand: return "hand.raised"
        case .lasso: return "lasso"
        case .gradient: return "rectangle.lefthalf.inset.filled"
        case .shape: return "square.on.circle"
        case .mask: return "rectangle.inset.filled"
        }
    }
}

enum Blend: String, Codable, CaseIterable {
    case normal = "正常", multiply = "正片叠底", screen = "滤色", overlay = "叠加"
    case burn = "颜色加深", dodge = "颜色减淡", hard = "强光", exclusion = "排除"
    case dark = "变暗", light = "变亮", soft = "柔光", difference = "差值"
    var mode: BlendMode {
        switch self {
        case .normal: return .normal
        case .burn: return .colorBurn
        case .dodge: return .colorDodge
        case .hard: return .hardLight
        case .exclusion: return .exclusion
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .dark: return .darken
        case .light: return .lighten
        case .soft: return .softLight
        case .difference: return .difference
        }
    }
}

enum Filter: Int, CaseIterable {
    case brightness, contrast, saturation, blur, sharpen, gray, sepia, negative, levels
    var label: String { ["亮度","对比度","饱和度","模糊","锐化","黑白","怀旧","反相","自动色阶"][rawValue] }
    var adjustable: Bool { rawValue < 5 }
}

struct Stroke: Codable {
    var points: [CGPoint]
    var color: UInt32
    var width: CGFloat
    var opacity: Double
    var erased: Bool
    var clip: Region?
}

struct Layer: Identifiable, Codable {
    enum Kind: String, Codable { case photo, summit, alpine, text, ink, birds, fill, gradient, shape }
    var id = UUID()
    var name: String
    var kind: Kind
    var bounds: CGRect
    var visible = true
    var locked = false
    var opacity: Double = 1
    var blend: Blend = .normal
    var color: UInt32 = 0xfff3d5
    var fontSize: CGFloat = 72
    var tracking: CGFloat = 0
    var strokes: [Stroke] = []
    var photo: Data?
    var second: UInt32 = 0
    var oval = false
    var angle: Double = 0
    var flip = false
    var maskRegion: Region?
    var inverted = false
    var maskOff = false
    var maskFeather: CGFloat?
    var tone = Tone()
    var grade = Grade()
    var raw: RawAsset?
    var versions: [PhotoVersion]?
    var corrections: [Correction]?
    var retouch: [RepairStroke]?
    var alias: String?
    var title: String { alias ?? name }
    var editable: Bool { visible && !locked }

    mutating func translate(_ by: CGSize) {
        bounds = bounds.offsetBy(dx: by.width, dy: by.height)
        maskRegion = maskRegion?.offsetBy(dx: by.width, dy: by.height)
        for i in strokes.indices {
            strokes[i].points = strokes[i].points.map { CGPoint(x: $0.x + by.width, y: $0.y + by.height) }
            strokes[i].clip = strokes[i].clip?.offsetBy(dx: by.width, dy: by.height)
        }
    }
}

struct Project: Codable {
    var name: String
    var size: CGSize
    var layers: [Layer]
    var index: Int
    var lastAction = "打开画布"
    var active: Layer {
        get { layers[index] }
        set { layers[index] = newValue }
    }
    var frame: CGRect { CGRect(origin: .zero, size: size) }

    static func summit() -> Project {
        let frame = CGRect(x:0,y:0,width:1122,height:1402)
        return Project(name:"山谷晨雾",size:frame.size,layers:[
            Layer(name:"晨雾",kind:.summit,bounds:frame)
        ], index:0)
    }

    static func alpine() -> Project {
        let frame = CGRect(x: 0, y: 0, width: 1080, height: 1350)
        return Project(name: "阿尔卑斯山", size: frame.size, layers: [
            Layer(name: "日落山谷", kind: .alpine, bounds: frame),
            Layer(name: "飞鸟", kind: .birds, bounds: CGRect(x: 670, y: 430, width: 180, height: 100)),
            Layer(name: "DOLOMITES   •   ITALY", kind: .text,
                  bounds: CGRect(x: 0, y: 314, width: 1080, height: 60), fontSize: 24, tracking: 8),
            Layer(name: "ALPINE", kind: .text,
                  bounds: CGRect(x: 0, y: 134, width: 1080, height: 178), fontSize: 151, tracking: 22),
            Layer(name: "图层 1", kind: .ink, bounds: frame)
        ], index: 0)
    }

    static func blank(width: CGFloat, height: CGFloat) -> Project {
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        return Project(name: "未命名", size: frame.size, layers: [
            Layer(name: "背景", kind: .fill, bounds: frame, locked: true, color: 0xffffff),
            Layer(name: "图层 1", kind: .ink, bounds: frame)
        ], index: 1)
    }
}

struct Editor {
    var doc = Project.summit()
    var past: [Project] = []
    var future: [Project] = []
    var tool = Tool.hand
    var color = palette[0]
    var width: CGFloat = 36
    var opacity = 1.0
    var selection: Region?
    var secondary: UInt32 = 0x7146fe
    var oval = false
    var zoom: CGFloat = 1
    var pan: CGSize = .zero
    var notice: String?
    var revision = 0

    mutating func checkpoint(_ label: String? = nil) {
        past.append(doc)
        doc.lastAction = label ?? tool.rawValue
        if past.count > 24 { past.removeFirst() }
        future.removeAll()
        revision += 1
    }

    mutating func undo(_ redo: Bool = false) {
        if redo {
            guard let next = future.popLast() else { return }
            past.append(doc)
            doc = next
        } else {
            guard let previous = past.popLast() else { return }
            future.append(doc)
            doc = previous
        }
        selection = nil
        revision += 1
    }

    mutating func fit() {
        pan = .zero
        zoom = 1
    }

    mutating func replace(_ new: Project) {
        checkpoint()
        doc = new
        selection = nil
        tool = .brush
        fit()
    }

    mutating func add(_ layer: Layer) {
        guard doc.layers.count < 32 else { notice = "最多支持 32 个图层"; return }
        checkpoint("新建图层")
        doc.index += 1
        doc.layers.insert(layer, at: doc.index)
    }

    mutating func duplicate() {
        var layer = doc.active
        layer.id = UUID()
        layer.alias = layer.title+" 副本"
        layer.locked = false
        add(layer)
    }

    mutating func reorder(_ delta: Int) {
        let next = doc.index + delta
        guard doc.layers.indices.contains(next) else { return }
        checkpoint("图层顺序")
        doc.layers.swapAt(doc.index, next)
        doc.index = next
    }

    mutating func remove() {
        guard doc.layers.count > 1, !doc.active.locked else { return }
        checkpoint("删除图层")
        doc.layers.remove(at: doc.index)
        doc.index = min(doc.index, doc.layers.count - 1)
    }

    mutating func crop(to bounds: CGRect) {
        let rect = bounds.integral.intersection(doc.frame)
        guard rect.width >= 8, rect.height >= 8 else {
            notice = "裁剪区域太小"
            return
        }
        if rect == doc.frame { return }
        checkpoint("裁剪")
        for i in doc.layers.indices {
            doc.layers[i].translate(CGSize(width: -rect.minX, height: -rect.minY))
        }
        doc.size = rect.size
        selection = nil
        tool = .move
        fit()
    }

    mutating func resizeActive(_ factor: CGFloat) {
        let layer = doc.active
        guard layer.editable else { return }
        let box = layer.bounds
        let w = box.width * factor, h = box.height * factor
        guard min(w,h) >= 4, max(w,h) < 20000 else { return }
        checkpoint()
        doc.active.bounds = CGRect(x: box.midX-w/2, y: box.midY-h/2, width: w, height: h)
        doc.active.fontSize *= factor
        doc.active.tracking *= factor
        let transform = CGAffineTransform(translationX: box.midX, y: box.midY)
            .scaledBy(x: factor, y: factor).translatedBy(x: -box.midX, y: -box.midY)
        doc.active.maskRegion = layer.maskRegion?.applying(transform)
        for i in layer.strokes.indices {
            doc.active.strokes[i].points = layer.strokes[i].points.map { $0.applying(transform) }
            doc.active.strokes[i].width *= factor
            doc.active.strokes[i].clip = layer.strokes[i].clip?.applying(transform)
        }
    }
}


struct Tone: Codable {
    var brightness = 0.0
    var saturation = 1.0
    var contrast = 1.0
    var hue = 0.0
    var shadow = 0.0
}

struct Region: Codable {
    var bounds: CGRect
    var points: [CGPoint] = []

    func path(_ scale: CGFloat) -> Path {
        if points.isEmpty { return Path(bounds.applying(CGAffineTransform(scaleX: scale,y: scale))) }
        var path = Path()
        for (i,p) in points.enumerated() {
            let q = CGPoint(x:p.x*scale,y:p.y*scale)
            if i == 0 { path.move(to:q) } else { path.addLine(to:q) }
        }
        path.closeSubpath()
        return path
    }

    func applying(_ transform: CGAffineTransform) -> Region {
        Region(bounds:bounds.applying(transform),points:points.map { $0.applying(transform) })
    }

    func offsetBy(dx: CGFloat, dy: CGFloat) -> Region {
        applying(CGAffineTransform(translationX:dx,y:dy))
    }
}

extension Editor {
    mutating func makeMask() {
        guard doc.active.editable, let selection else { notice = "先框选或使用套索，再为可见且未锁定的图层建立蒙版"; return }
        checkpoint("从选区创建蒙版")
        doc.active.maskRegion = selection
        doc.active.maskOff = false
        doc.active.maskFeather = nil
        doc.active.inverted = false
        self.selection = nil
    }

    mutating func jump(_ offset: Int) {
        for _ in 0..<abs(offset) { undo(offset > 0) }
    }
}

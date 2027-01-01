#if os(iOS)
import SwiftUI
import PhotosUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

struct OutputFile: FileDocument {
    static var readableContentTypes: [UTType] { [.png, .jpeg, .json, FormatChoice.webp.type] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum StudioError: LocalizedError {
    case invalid, failed, empty
    var errorDescription: String? {
        switch self {
        case .invalid: return "无法读取文件或尺寸过大。请使用 Luma 工程或有效的照片。"
        case .failed: return "图像处理失败，请尝试较小的画布。"
        case .empty: return "当前图层为空或已锁定，请在图层面板选择可见、未锁定的内容。"
        }
    }
}

actor Storage {
    static let shared = Storage()
    static var url: URL {
        URL.applicationSupportDirectory.appending(path: "Luma.json")
    }
    func save(_ doc: Project) throws {
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        let file = try JSONEncoder().encode(doc)
        guard file.count<=230_000_000 else { throw StudioError.invalid }
        try file.write(to: Self.url, options: .atomic)
    }

    static func load(_ url: URL) throws -> Project {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              length <= 230_000_000 else { throw StudioError.invalid }
        let doc = try JSONDecoder().decode(Project.self,from:Data(contentsOf:url))
        let s = doc.size
        guard s.width >= 1, s.height >= 1, max(s.width,s.height) <= 8192, s.width*s.height <= 12_000_000,
              doc.layers.count <= 32, doc.layers.indices.contains(doc.index),
              Set(doc.layers.map(\.id)).count == doc.layers.count else { throw StudioError.invalid }
        for layer in doc.layers {
            if let asset = layer.raw {
                guard layer.kind == .photo, asset.tuning.valid, asset.original.count<=96000000,
                      asset.description.count<=512 else { throw StudioError.invalid }
            }
            guard layer.snapshots.count<=10, layer.snapshots.allSatisfy(\.valid),
                  Set(layer.snapshots.map(\.id)).count == layer.snapshots.count else { throw StudioError.invalid }
            let r = layer.bounds
            guard (0...160).contains(layer.maskFeather ?? 0), layer.repairs.count <= 64, layer.repairs.allSatisfy(\.valid), layer.masks.count <= 8, layer.masks.allSatisfy(\.valid), layer.grade.valid, r.width > 0, r.height > 0, max(r.width,r.height) <= 20000,
                  abs(r.midX) < 1e7, abs(r.midY) < 1e7,
                  (0...1).contains(layer.opacity), (0...10000).contains(layer.fontSize),
                  layer.name.count <= 512, abs(layer.tracking) <= 10000 else { throw StudioError.invalid }
            if layer.kind == .photo {
                guard let data = layer.photo, let src = CGImageSourceCreateWithData(data as CFData,nil),
                      let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                      let w = props[kCGImagePropertyPixelWidth] as? Int,
                      let h = props[kCGImagePropertyPixelHeight] as? Int,
                      (1...8192).contains(w), (1...8192).contains(h), w*h <= 12_000_000 else { throw StudioError.invalid }
            }
            for stroke in layer.strokes {
                guard (0...20000).contains(stroke.width), (0...1).contains(stroke.opacity),
                      stroke.points.allSatisfy({ abs($0.x) < 1e7 && abs($0.y) < 1e7 }) else { throw StudioError.invalid }
            }
        }
        return doc
    }

    static func photo(_ data: Data) throws -> Layer {
        guard let src = CGImageSourceCreateWithData(data as CFData,nil) else { throw StudioError.invalid }
        guard let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { throw StudioError.invalid }
        let ratio = min(1,sqrt(11_990_000/(Double(w)*Double(h))))
        let maxEdge = max(1,min(8192,Int(Double(max(w,h))*ratio)))
        let settings: [CFString:Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src,0,settings as CFDictionary),
              let png = UIImage(cgImage:image).pngData() else { throw StudioError.invalid }
        return Layer(name:"照片",kind:.photo,bounds:CGRect(x:0,y:0,width:image.width,height:image.height),photo:png)
    }
}

enum Magick {
    static func process(_ image: CGImage, operation: Int, amount: Double) throws -> Data {
        let w = image.width, h = image.height
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let space = CGColorSpace(name:CGColorSpace.sRGB),
              let context = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,
                                      space:space,bitmapInfo:format),
              let bytes = context.data?.assumingMemoryBound(to:UInt8.self) else { throw StudioError.failed }
        context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        guard LumaFilter(bytes,w*h*4,w,h,Int32(operation),amount) == 1,
              let cg = context.makeImage(), let png = UIImage(cgImage:cg).pngData() else {
            throw StudioError.failed
        }
        return png
    }
}

extension Studio {
    func restore() {
        guard !restored else { return }
        restored = true
        recent = UserDefaults.standard.stringArray(forKey:"recipes") ?? []
        if let data = UserDefaults.standard.data(forKey:"looks"),
           let looks = try? JSONDecoder().decode([Look].self,from:data) {
            savedLooks = Array(looks.filter { $0.grade.valid }.prefix(12))
            nextLook = max(1,UserDefaults.standard.integer(forKey:"nextLook"))
        }
        if FileManager.default.fileExists(atPath:Storage.url.path) {
            do { model.doc = try Storage.load(Storage.url); switchMode(model.doc.active.hasPhoto) }
            catch { model.notice = "无法恢复上次的画布" }
        }
    }

    func loadPhoto(_ item: PhotosPickerItem) {
        busy = true
        Task { @MainActor in
            defer { busy = false; photo = nil }
            do {
                guard let data = try await item.loadTransferable(type:Data.self) else { throw StudioError.invalid }
                var layer = try await Task.detached { try Storage.photo(data) }.value
                let size = layer.bounds.size
                if importingLayer {
                    let s = min(model.doc.size.width/size.width,model.doc.size.height/size.height)
                    layer.bounds = CGRect(x:(model.doc.size.width-size.width*s)/2,
                                          y:(model.doc.size.height-size.height*s)/2,
                                          width:size.width*s,height:size.height*s)
                    model.add(layer)
                    switchMode(false)
                } else {
                    model.replace(Project(name:"照片",size:size,layers:[layer],index:0))
                    switchMode(true)
                }
            } catch { model.notice = error.localizedDescription }
        }
    }

    func openFile(_ result: Result<URL,Error>) {
        guard case .success(let url) = result else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { model.replace(try await Task.detached { try Storage.load(url) }.value); switchMode(model.doc.active.hasPhoto) }
            catch { model.notice = StudioError.invalid.localizedDescription }
        }
    }

    func export(_ type: UTType) {
        let data: Data?
        if type == .json {
            data = try? JSONEncoder().encode(model.doc)
            if let data, data.count>230_000_000 {
                model.notice = "工程超过 230 MB，请先减少图层或导出合成照片"
                return
            }
        } else {
            let content = Artboard(project:model.doc,scale:1)
                .background(type == .jpeg ? Color.white : Color.clear)
                .environment(\.colorScheme,.dark)
            let renderer = ImageRenderer(content:content)
            renderer.scale = 1
            let image = renderer.uiImage
            data = type == .png ? image?.pngData() : image?.jpegData(compressionQuality:0.95)
        }
        guard let data else { model.notice = StudioError.failed.localizedDescription; return }
        output = OutputFile(data)
        exportType = type
        exporting = true
    }

    func applyFilter() {
        let layer = model.doc.active
        guard layer.editable && (layer.kind != .ink || !layer.strokes.isEmpty) else {
            model.notice = StudioError.empty.localizedDescription
            return
        }
        let frame = model.doc.frame
        let content = Plane(layer:layer,scale:1)
            .frame(width:frame.width,height:frame.height).clipped().compositingGroup()
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let source = renderer.cgImage else { model.notice = StudioError.failed.localizedDescription; return }
        let op = effect.rawValue, adjustment = amount
        panel = nil
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let data = try await Task.detached(priority:.userInitiated) {
                    try Magick.process(source,operation:op,amount:adjustment)
                }.value
                model.checkpoint(effect.label)
                model.doc.active = Layer(id:layer.id,name:layer.name,kind:.photo,bounds:frame,
                                         opacity:layer.opacity,blend:layer.blend,photo:data)
            } catch { model.notice = error.localizedDescription }
        }
    }
}
#endif

#if os(iOS)
extension Studio {
    // Render the composite at document resolution, independent of zoom.
    func compositeLayers(mergeDown: Bool) {
        var snapshot = model.doc
        let index = snapshot.index
        let title = mergeDown ? "向下合并" : "盖印可见图层"
        if mergeDown {
            guard index>0, snapshot.active.editable, snapshot.layers[index-1].editable else {
                model.notice = "请先显示并解锁相邻的两个图层"
                return
            }
            snapshot.layers = [snapshot.layers[index-1],snapshot.active]
            snapshot.index = 1
        } else {
            guard snapshot.layers.count<32 else { model.notice = "最多支持 32 个图层"; return }
            guard snapshot.layers.contains(where:{ $0.visible }) else { return }
        }
        let renderer = ImageRenderer(content:Artboard(project:snapshot,scale:1))
        renderer.scale = 1
        guard let png = renderer.uiImage?.pngData() else { model.notice = StudioError.failed.localizedDescription; return }
        let result = Layer(name:title,kind:.photo,bounds:model.doc.frame,photo:png)
        model.checkpoint(title)
        if mergeDown {
            model.doc.layers.replaceSubrange((index-1)...index,with:[result])
            model.doc.index = index-1
        } else {
            model.doc.layers.append(result)
            model.doc.index = model.doc.layers.count-1
        }
        model.selection = nil
        switchMode(false)
    }
}
#endif

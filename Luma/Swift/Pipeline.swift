#if os(iOS)
import SwiftUI
import UIKit

struct Pipeline: Sendable {
    var engine: Int
    var recipe: String
    var cimgMode: Int
    var amount: Double
    var factor: Double

    struct Reason: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    func execute(_ source: CGImage) throws -> Layer {
        let w = source.width, h = source.height
        let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let space = CGColorSpace(name:CGColorSpace.sRGB),
              let input = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,
                                    space:space,bitmapInfo:format),
              let bytes = input.data?.assumingMemoryBound(to:UInt8.self) else { throw StudioError.failed }
        input.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
        defer { withExtendedLifetime(input) {} }
        var outW = w, outH = h
        let image: CGImage?
        var title = "ImageMagick"
        switch engine {
        case 0:
            var error = [CChar](repeating:0,count:512)
            guard let result = LumaRun(bytes,w*h*4,&outW,&outH,recipe,&error,512) else {
                throw Reason(message:String(cString:error))
            }
            let data = Data(bytesNoCopy:result,count:outW*outH*4,deallocator:.free)
            guard let provider = CGDataProvider(data:data as CFData) else { throw StudioError.failed }
            image = CGImage(width:outW,height:outH,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:outW*4,
                            space:space,bitmapInfo:CGBitmapInfo(rawValue:format),provider:provider,
                            decode:nil,shouldInterpolate:true,intent:.defaultIntent)
            title += " " + String(recipe.prefix(48))
        case 1:
            guard LumaCImg(bytes,Int32(w),Int32(h),Int32(cimgMode),amount) == 1 else { throw StudioError.failed }
            image = input.makeImage()
            title = "CImg · " + ["降噪","锐化","腐蚀","膨胀"][cimgMode]
        default:
            outW = max(1,Int(Double(w)*factor))
            outH = max(1,Int(Double(h)*factor))
            guard max(outW,outH)<=8192, outW*outH <= 12_000_000,
                  let output = CGContext(data:nil,width:outW,height:outH,bitsPerComponent:8,
                                         bytesPerRow:4*outW,space:space,bitmapInfo:format),
                  let ptr = output.data?.assumingMemoryBound(to:UInt8.self),
                  LumaScale(bytes,Int32(w),Int32(h),ptr,Int32(outW),Int32(outH)) == 1 else {
                throw Reason(message:"缩放后最长边不能超过 8192 px，最多 1200 万像素")
            }
            image = output.makeImage()
            title = "stb · \(outW) × \(outH)"
        }
        guard let image, let data = UIImage(cgImage:image).pngData() else { throw StudioError.failed }
        return Layer(name:title,kind:.photo,bounds:CGRect(x:(w-outW)/2,y:(h-outH)/2,width:outW,height:outH),photo:data)
    }
}

extension Studio {
    func saveRecipe() {
        guard !recipe.isEmpty, recipe.utf8.count < 4096 else { transcript = "参数长度无效"; return }
        recent.removeAll { $0 == recipe }
        recent = Array(([recipe]+recent).prefix(30))
        UserDefaults.standard.set(recent,forKey:"recipes")
        transcript = "已存储到本机"
    }

    func runPipeline() {
        let layer = model.doc.active
        guard layer.visible, layer.kind != .ink || !layer.strokes.isEmpty else {
            transcript = "当前图层为空或隐藏，请先在图层面板选择有内容的图层。"
            return
        }
        let frame = model.doc.frame
        let renderer = ImageRenderer(content:Plane(layer:layer,scale:1)
            .frame(width:frame.width,height:frame.height).clipped())
        renderer.scale = 1
        guard let source = renderer.cgImage else { transcript = "无法读取图层"; return }
        let task = Pipeline(engine:engine,recipe:recipe,cimgMode:effectIndex,amount:strength,factor:factor)
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let result = try await Task.detached(priority:.userInitiated) { try task.execute(source) }.value
                guard model.doc.layers.count < 32 else { throw ReasonLimit() }
                model.add(result)
                model.doc.layers[model.doc.index-1].visible = false
                model.doc.active.blend = layer.blend
                model.doc.active.opacity = layer.opacity
                model.doc.lastAction = result.name
                if engine == 0 { saveRecipe() }
                transcript = ""
                panel = nil
                switchMode(developing)
            } catch { transcript = error.localizedDescription }
        }
    }

    struct ReasonLimit: LocalizedError {
        var errorDescription: String? { "已达到 32 层上限" }
    }

    func refreshPreview() async {
        previewImage = nil
        let s = model.doc.size
        let k = min(1,440/max(s.width,s.height))
        let renderer = ImageRenderer(content:Plane(layer:model.doc.active,scale:k)
            .frame(width:s.width*k,height:s.height*k).clipped())
        renderer.scale = 1
        let op = effect.rawValue, value = effect == .blur ? amount*k : amount
        do {
            try await Task.sleep(for:.milliseconds(140))
            guard let source = renderer.cgImage else { return }
            let png = try await Task.detached { try Magick.process(source,operation:op,amount:value) }.value
            try Task.checkCancellation()
            previewImage = UIImage(data:png)
        } catch { }
    }
}
#endif


#if os(iOS)
import PhotosUI
extension Studio {
    func runBatch(_ folder: URL) {
        let items = batchPhotos
        let pipeline = Pipeline(engine:engine,recipe:recipe,cimgMode:effectIndex,amount:strength,factor:factor)
        let settings = outputSettings
        let syncGrade:Grade? = syncing ? model.doc.active.grade : nil
        let ext = syncGrade == nil ? "png" : settings.format.rawValue.lowercased()
        let prefix = "Luma-" + String(UUID().uuidString.prefix(8))
        busy = true
        Task { @MainActor in
            let granted = folder.startAccessingSecurityScopedResource()
            defer {
                if granted { folder.stopAccessingSecurityScopedResource() }
                batchPhotos = []
                batchStatus = ""
                busy = false
            }
            var failures = [Int]()
            var lastError = ""
            for (index,item) in items.enumerated() {
                batchStatus = "\(index+1) / \(items.count)"
                let file = folder.appendingPathComponent("\(prefix)-\(index+1).\(ext)")
                do {
                    guard let data = try await item.loadTransferable(type:Data.self) else { throw StudioError.invalid }
                    try await Task.detached(priority:.userInitiated) {
                        try autoreleasepool {
                            let layer = try Storage.photo(data)
                            guard let png = layer.photo, let input = UIImage(data:png)?.cgImage else { throw StudioError.failed }
                            let output:Data
                            if let grade = syncGrade {
                                output = try NativePhoto.encode(input,options:settings,grade:grade)
                            } else {
                                guard let processed = try pipeline.execute(input).photo else { throw StudioError.failed }
                                output = processed
                            }
                            try output.write(to:file,options:.withoutOverwriting)
                        }
                    }.value
                } catch {
                    failures.append(index+1)
                    lastError = error.localizedDescription
                }
            }
            if syncGrade == nil && engine == 0 && failures.count < items.count { saveRecipe() }
            let summary = "已保存 \(items.count-failures.count) / \(items.count) 张 \(ext.uppercased()) · \(prefix)"
            transcript = failures.isEmpty ? summary : "\(summary)\n失败序号 \(failures) · \(lastError)"
            if syncGrade != nil { model.notice = transcript; syncing = false }
        }
    }
}
#endif

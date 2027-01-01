#if os(iOS)
import Foundation
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import UIKit

extension FormatChoice {
    var type:UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .webp: return UTType.webP
        }
    }
}

enum NativePhoto {
    private static let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue

    struct Problem:LocalizedError {
        var text:String
        var errorDescription:String? { text }
    }

    static func raw(_ url:URL?,previous:RawAsset?,tuning:RawTuning) throws -> Layer {
        let bytes:Data
        if let url {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let count = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
                  (64...96_000_000).contains(count) else {
                throw Problem(text:"RAW 文件大小须在 96 MB 以内")
            }
            bytes = try Data(contentsOf:url)
        } else if let previous { bytes = previous.original }
        else { throw StudioError.invalid }
        guard tuning.valid else { throw StudioError.invalid }
        var width = 0, height = 0
        var description = [CChar](repeating:0,count:300)
        let result = bytes.withUnsafeBytes { (ptr:UnsafeRawBufferPointer) in
            LumaRaw(ptr.bindMemory(to:UInt8.self).baseAddress,bytes.count,&width,&height,
                    Int32(tuning.whiteBalance),Int32(tuning.highlights),tuning.exposure,&description,300)
        }
        guard let result else {
            throw Problem(text:"LibRaw 无法显影此照片。"+String(cString:description))
        }
        let pixels = Data(bytesNoCopy:result,count:width*height*4,deallocator:.free)
        guard let space = CGColorSpace(name:CGColorSpace.sRGB),
              let provider = CGDataProvider(data:pixels as CFData),
              let source = CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,
                bytesPerRow:width*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:flags),
                provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { throw StudioError.failed }
        let ratio = min(1,8192/Double(max(width,height)),sqrt(11990000/Double(width*height)))
        let image:CGImage
        if ratio<1 {
            let w = max(1,Int(Double(width)*ratio)), h = max(1,Int(Double(height)*ratio))
            guard let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,
                bytesPerRow:4*w,space:space,bitmapInfo:flags) else { throw StudioError.failed }
            ctx.interpolationQuality = .high
            ctx.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
            guard let scaled = ctx.makeImage() else { throw StudioError.failed }
            image = scaled
        } else { image = source }
        guard let png = UIImage(cgImage:image).pngData() else { throw StudioError.failed }
        let asset = RawAsset(original:bytes,tuning:tuning,description:String(cString:description))
        return Layer(name:"RAW",kind:.photo,bounds:CGRect(x:0,y:0,width:image.width,height:image.height),
                     photo:png,raw:asset)
    }

    static func encode(_ source:CGImage,options:OutputSettings,grade:Grade? = nil) throws -> Data {
        let w = source.width, h = source.height
        guard w>0,h>0,w<=8192,h<=8192,w*h<=12000000,
              let space = CGColorSpace(name:CGColorSpace.sRGB),
              let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                  space:space,bitmapInfo:flags),
              let ptr = ctx.data?.assumingMemoryBound(to:UInt8.self) else { throw StudioError.failed }
        defer { withExtendedLifetime(ctx) {} }
        let rect = CGRect(x:0,y:0,width:w,height:h)
        ctx.draw(source,in:rect)
        if let grade {
            let layer = Layer(name:"同步调色",kind:.photo,bounds:rect,grade:grade)
            layer.developPixels(ptr,w,h)
        }
        let factor = options.edge>0 ? min(1,Double(options.edge)/Double(max(w,h))) : 1
        let width = max(1,Int((Double(w)*factor).rounded()))
        let height = max(1,Int((Double(h)*factor).rounded()))
        var scaled = Data(count:factor<1 ? width*height*4 : 0)
        func encodePixels(_ rgba:UnsafeMutablePointer<UInt8>) throws -> Data {
            if options.format == .webp {
                var count = 0
                guard let encoded = LumaWebP(rgba,Int32(width),Int32(height),Int32(options.quality*100),
                                              options.lossless ? 1 : 0,&count), count>0 else { throw StudioError.failed }
                defer { LumaWebPFree(encoded) }
                return Data(bytes:encoded,count:count)
            }
            if options.format == .jpeg {
                for i in 0..<(width*height) {
                    let a = 255-Int(rgba[4*i+3])
                    if a>0 {
                        for c in 0..<3 { rgba[4*i+c] = UInt8(min(255,a+Int(rgba[4*i+c]))) }
                        rgba[4*i+3] = 255
                    }
                }
            }
            var target = space
            if options.p3 {
                guard let p3 = CGColorSpace(name:CGColorSpace.displayP3),
                      LumaDisplayP3(rgba,width*height)==1 else { throw StudioError.failed }
                target = p3
            }
            let output = NSMutableData()
            guard let context = CGContext(data:rgba,width:width,height:height,bitsPerComponent:8,
                                          bytesPerRow:width*4,space:target,bitmapInfo:flags),
                  let image = context.makeImage(),
                  let dest = CGImageDestinationCreateWithData(output as CFMutableData,options.format.type.identifier as CFString,1,nil)
                  else { throw StudioError.failed }
            let config = [kCGImageDestinationLossyCompressionQuality:options.quality] as CFDictionary
            CGImageDestinationAddImage(dest,image,options.format == .jpeg ? config : nil)
            guard CGImageDestinationFinalize(dest) else { throw StudioError.failed }
            return output as Data
        }
        if factor == 1 { return try encodePixels(ptr) }
        return try scaled.withUnsafeMutableBytes { (out:UnsafeMutableRawBufferPointer) in
            guard let q = out.bindMemory(to:UInt8.self).baseAddress,
                  LumaScale(ptr,Int32(w),Int32(h),q,Int32(width),Int32(height)) == 1 else { throw StudioError.failed }
            return try encodePixels(q)
        }
    }
}

extension Studio {
    func requestRaw() {
        panel = nil
        openingRaw = true
        showFiles = true
    }

    func developRaw(_ file:URL?) {
        let previous = file == nil ? model.doc.active.raw : nil
        let tuning = file == nil ? rawTuning : RawTuning()
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let layer = try await Task.detached(priority:.userInitiated) {
                    try NativePhoto.raw(file,previous:previous,tuning:tuning)
                }.value
                if let file {
                    let name = String(file.deletingPathExtension().lastPathComponent.prefix(70))
                    model.replace(Project(name:name,size:layer.bounds.size,layers:[layer],index:0))
                    switchMode(true)
                    selectModule(.raw)
                } else {
                    model.checkpoint("RAW 重新显影")
                    model.doc.active.photo = layer.photo
                    model.doc.active.raw = layer.raw
                }
                rawTuning = tuning
            } catch { model.notice = error.localizedDescription }
        }
    }

    func exportPhoto() {
        let options = outputSettings
        let renderer = ImageRenderer(content:Artboard(project:model.doc,scale:1).environment(\.colorScheme,.dark))
        renderer.scale = 1
        guard let source = renderer.cgImage else { model.notice = "无法合成照片"; return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let bytes = try await Task.detached(priority:.userInitiated) {
                    try NativePhoto.encode(source,options:options)
                }.value
                exportType = options.format.type
                output = OutputFile(bytes)
                exporting = true
            } catch { model.notice = error.localizedDescription }
        }
    }
}
#endif

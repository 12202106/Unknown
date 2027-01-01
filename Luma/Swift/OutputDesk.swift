import SwiftUI
import Foundation

extension Studio {
    var outputPanel:some View {
        VStack(alignment:.leading,spacing:12) {
            heading("导出照片")
            choices(["当前合成","批量同步调色"],selection:Binding(get:{ syncing ? 1 : 0 },set:{ syncing = $0 == 1 }))
            if syncing {
                Text("将当前层的全局调色、效果、细节和几何应用于最多 32 张照片。排除局部蒙版、修复和叠加图层。")
                    .font(.caption).opacity(0.78)
            }
            Text("文件类型").font(.caption)
            choices(["JPEG","PNG","WebP"],selection:Binding(get:{
                FormatChoice.allCases.firstIndex(of:outputSettings.format) ?? 0
            },set:{ outputSettings.format = FormatChoice.allCases[$0] }))
            if outputSettings.format == .webp {
                choices(["有损压缩","无损压缩"],selection:Binding(get:{ outputSettings.lossless ? 1 : 0 },
                                                         set:{ outputSettings.lossless = $0 == 1 }))
            } else {
                choices(["sRGB","Display P3"],selection:Binding(get:{ outputSettings.p3 ? 1 : 0 },
                                                               set:{ outputSettings.p3 = $0 == 1 }))
            }
            if outputSettings.format == .jpeg || (outputSettings.format == .webp && !outputSettings.lossless) {
                FineSlider(label:"画质",value:outputSettings.quality,range:0.1...1,
                           changed:{ outputSettings.quality = $0 },ended:{})
            }
            Text("最长边 · 仅缩小").font(.caption)
            choices(["原尺寸","4096","2048","1080"],selection:Binding(get:{
                [0,4096,2048,1080].firstIndex(of:outputSettings.edge) ?? 0
            },set:{ outputSettings.edge = [0,4096,2048,1080][$0] }))
            Text(outputSettings.tag).font(.subheadline).foregroundStyle(violet)
            #if os(iOS)
            Button(syncing ? "选择照片" : "导出至文件") {
                panel = nil
                if syncing { batchPhotos = []; showBatch = true }
                else { exportPhoto() }
            }.buttonStyle(.glassProminent)
            #else
            Text("导出和批量照片选择需要 iOS 原生环境。").font(.caption).opacity(0.76)
            #endif
        }.padding(18)
    }
}

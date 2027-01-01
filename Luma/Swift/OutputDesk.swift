import SwiftUI

extension Studio {
    var outputPanel:some View {
        Form {
            Section {
                Picker("范围",selection:$syncing) {
                    Text("当前合成").tag(false)
                    Text("批量同步调色").tag(true)
                }.pickerStyle(.segmented)
                if syncing {
                    Text("将全局调色、效果、细节和几何同步至最多 32 张照片。局部蒙版、修复和叠加图层保留在当前工程。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("文件") {
                Picker("格式",selection:$outputSettings.format) {
                    ForEach(FormatChoice.allCases,id:\.self) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                if outputSettings.format == .webp {
                    Toggle("无损压缩",isOn:$outputSettings.lossless)
                } else {
                    Picker("色彩空间",selection:$outputSettings.p3) {
                        Text("sRGB").tag(false)
                        Text("Display P3").tag(true)
                    }
                }
                if outputSettings.format == .jpeg || (outputSettings.format == .webp && !outputSettings.lossless) {
                    FineSlider(label:"画质",value:outputSettings.quality,range:0.1...1,
                               changed:{ outputSettings.quality = $0 },ended:{},formatter:{"\(Int(($0*100).rounded()))%"})
                }
                Picker("最长边",selection:$outputSettings.edge) {
                    Text("原尺寸").tag(0)
                    ForEach([4096,2048,1080],id:\.self) { n in Text("\(n) px").tag(n) }
                }
            }
            Section {
                Button(syncing ? "选择照片" : "导出至文件",systemImage:syncing ? "photo.stack" : "square.and.arrow.up") {
                    dismissThen {
                        if syncing { batchPhotos = []; showBatch = true }
                        else { exportPhoto() }
                    }
                }
            } footer: { Text(outputSettings.tag) }
        }
    }
}

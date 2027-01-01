import SwiftUI
import Foundation

extension Studio {
    static let examples = [
        "-modulate 108,118,100 -unsharp 0x1",
        "-colorspace gray -contrast-stretch 1%x1%",
        "-sigmoidal-contrast 5x50% -sepia-tone 80%",
        "-channel RGB -negate +channel",
        "-posterize 5 -rotate 90",
        "-morphology Dilate 'Diamond:1'",
        "-fill '#ffc266' -colorize 25%",
        "-resize 75% -sharpen 0x1"
    ]

    var terminalPanel: some View {
        VStack(spacing:10) {
            heading("离线工作台")
            HStack(spacing:6) {
                ForEach(0..<3,id:\.self) { i in
                    Button { engine = i; transcript = "" } label: {
                        Text(["ImageMagick","CImg","stb"][i]).font(.system(size:13,weight:.medium))
                            .frame(maxWidth:.infinity).frame(height:36)
                            .background(i == engine ? violet.opacity(0.4) : Color.white.opacity(0.07),in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
            Text("输入 · \(model.doc.active.name)  →  新图层").font(.caption).lineLimit(1)
            if engine == 0 {
                HStack {
                    Text("$").foregroundStyle(violet)
                    TextField("输入 magick 参数",text:$recipe)
                        #if os(iOS)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        #endif
                }.font(.system(size:14,design:.monospaced)).padding(12)
                    .background(.black.opacity(0.5),in:RoundedRectangle(cornerRadius:10))
                ScrollView {
                    VStack(alignment:.leading,spacing:4) {
                        ForEach(Array((recent+Self.examples).enumerated()),id:\.offset) { n, text in
                            Button { recipe = text } label: {
                                HStack {
                                    Text(n<recent.count ? "历史" : "›").foregroundStyle(violet)
                                    Text(text).multilineTextAlignment(.leading)
                                    Spacer()
                                }.frame(minHeight:34).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(height:140).font(.system(size:12,design:.monospaced))
                #if os(iOS)
                DisclosureGroup("可用参数") {
                    ScrollView {
                        Text(String(cString:LumaOptions())).font(.caption.monospaced()).textSelection(.enabled)
                    }.frame(height:90)
                }.font(.caption)
                #endif
            } else if engine == 1 {
                ForEach(0..<4,id:\.self) { n in
                    Button {
                        effectIndex = n
                    } label: {
                        HStack {
                            Text(["保边中值降噪","逆扩散锐化","形态学腐蚀","形态学膨胀"][n])
                            Spacer()
                            if effectIndex == n { Image(systemName:"checkmark") }
                        }.frame(height:38).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Text("强度 \(Int(strength))")
                Slider(value:$strength,in:1...100)
            } else {
                Text("高质量缩放 · \(Int(factor*100))%")
                Slider(value:$factor,in:0.05...3)
                Text("\(Int(model.doc.size.width*factor)) × \(Int(model.doc.size.height*factor)) px")
            }
            #if os(iOS)
            if !transcript.isEmpty {
                Text(transcript).font(.caption.monospaced()).foregroundStyle(Color.orange).lineLimit(4)
            }
            HStack {
                if engine == 0 {
                    Button("保存参数") { saveRecipe() }.buttonStyle(.glass)
                }
                Button("批处理") { syncing = false; batchPhotos = []; showBatch = true }.buttonStyle(.glass)
                Button("运行") { runPipeline() }.buttonStyle(.glassProminent)
            }
            #else
            Text("此预览不加载本机 C / C++ 库。请在 iOS 运行。")
                .font(.caption).opacity(0.75)
            #endif
        }.padding(16)
    }
}

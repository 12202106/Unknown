import SwiftUI
import Foundation

extension Studio {
    func selectModule(_ item:DevelopSection) {
        eyedropper = false
        sampled = nil
        section = item
        if item == .local || item == .heal || item == .focus { compare = false; model.fit() }
        if item == .optics { compare = false; model.fit() }
        if item == .raw { rawTuning = model.doc.active.raw?.tuning ?? RawTuning() }
        panel = nil
    }

    func autoLight() {
        let layer = model.doc.active
        guard layer.editable,
              let proof = PhotoCache.shared.render(layer.ungraded,scale:0.5) else {
            model.notice = "请先选择可编辑的照片层"; return
        }
        model.checkpoint("自动调光")
        model.doc.active.grade.autoLight(proof.lumaCounts)
        compare = false
    }

    var detailTools:some View {
        VStack(spacing:6) {
            HStack {
                Button(model.zoom>1 ? "适合屏幕" : "放大检查") {
                    if model.zoom>1 { model.fit() } else { model.zoom = 2.5 }
                }
                Spacer()
                Button("人像") {
                    model.checkpoint("人像细节")
                    model.doc.active.grade.detail.noise = 0.28
                    model.doc.active.grade.detail.chroma = 0.45
                    model.doc.active.grade.detail.sharpen = 0.21
                    model.doc.active.grade.detail.masking = 0.75
                    model.doc.active.grade.detail.texture = -0.17
                }
                Button("风光") {
                    model.checkpoint("风光细节")
                    model.doc.active.grade.detail.noise = 0.12
                    model.doc.active.grade.detail.chroma = 0.20
                    model.doc.active.grade.detail.sharpen = 0.29
                    model.doc.active.grade.detail.masking = 0.32
                    model.doc.active.grade.detail.texture = 0.21
                }
            }.font(.system(size:13,weight:.medium)).frame(height:31)
            level("锐化",\.detail.sharpen,range:0...1)
            level("半径",\.detail.radius,range:0...1)
            level("边缘蒙版",\.detail.masking,range:0...1)
            Divider()
            level("明亮度降噪",\.detail.noise,range:0...1)
            level("颜色降噪",\.detail.chroma,range:0...1)
        }
    }

    var opticsTools:some View {
        VStack(spacing:6) {
            HStack {
                Button(showGrid ? "隐藏网格" : "显示网格") { showGrid.toggle() }
                Spacer()
                Button(model.doc.active.grade.lens.constrain ? "✓ 约束裁剪" : "约束裁剪") {
                    model.checkpoint("约束裁剪")
                    model.doc.active.grade.lens.constrain.toggle()
                }
            }.font(.system(size:13,weight:.medium)).frame(height:32)
            FineSlider(label:"拉直",value:model.doc.active.grade.lens.angle,range:-1...1,
                       changed:{ v in
                editStart("拉直"); model.doc.active.grade.lens.angle = v
            },ended:editEnd,formatter:{ String(format:"%+.2f°",$0*15) })
            level("垂直透视",\.lens.vertical)
            level("水平透视",\.lens.horizontal)
            level("镜头畸变",\.lens.barrel)
            level("缩放",\.lens.scale)
            Text("建议先校正构图，再绘制局部蒙版和修复笔迹。").font(.caption).opacity(0.65)
        }
    }

    var versionTools:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                TextField("版本名称",text:$versionName).textFieldStyle(.roundedBorder)
                Button("保存版本") {
                    let name = versionName.isEmpty ? "版本 "+String(model.revision+1) : String(versionName.prefix(50))
                    model.checkpoint("保存版本")
                    model.doc.active.saveVersion(name)
                    versionName = ""
                }.buttonStyle(.glass)
            }
            HStack {
                Button("复制调色") { copiedGrade = model.doc.active.grade }
                Spacer()
                Button("粘贴调色") {
                    if let grade = copiedGrade {
                        model.checkpoint("粘贴调色")
                        model.doc.active.grade = grade
                    }
                }.disabled(copiedGrade == nil)
                Spacer()
                Button("历史记录") { panel = .history }
            }.font(.subheadline).frame(height:36)
            #if os(iOS)
            line("批量同步调色","square.on.square") { panel = .output; syncing = true }
            #endif
            Text("保留最近 10 个版本，包含调色、几何、蒙版和修复。").font(.caption).opacity(0.7)
            ForEach(Array(model.doc.active.snapshots.reversed())) { item in
                HStack {
                    Button {
                        model.checkpoint("恢复 "+item.name)
                        model.doc.active.restoreVersion(item)
                        maskIndex = 0
                        sampleAnchor = nil
                    } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(item.name).font(.subheadline.bold()).lineLimit(1)
                            Text("\(item.masks.count) 个蒙版  ·  \(item.repairs.count) 笔修复").font(.caption).opacity(0.7)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    icon("trash","移除版本") {
                        model.checkpoint("移除版本")
                        model.doc.active.snapshots.removeAll { $0.id == item.id }
                    }
                }.padding(8).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
            }
        }
    }

    var rawTools:some View {
        VStack(alignment:.leading,spacing:10) {
            if let raw = model.doc.active.raw {
                Text(raw.description).font(.caption)
                Text("白平衡").font(.caption).opacity(0.7)
                choices(["相机","自动","日光"],selection:$rawTuning.whiteBalance)
                Text("高光处理").font(.caption).opacity(0.7)
                choices(["剪切","混合","重建"],selection:$rawTuning.highlights)
                FineSlider(label:"显影曝光",value:rawTuning.exposure,range:-2...2,
                           changed:{ rawTuning.exposure = $0 },ended:{},
                           formatter:{ String(format:"%+.2f EV",$0) })
                #if os(iOS)
                Button("从源文件重新显影") { developRaw(nil) }.buttonStyle(.glassProminent)
                #endif
            }
            #if os(iOS)
            line("从文件打开 RAW","camera.aperture") { requestRaw() }
            #else
            Text("原生版支持从文件打开相机 RAW，网页只能处理内置样片。").font(.subheadline)
            #endif
            Text("LibRaw  ·  Little CMS  ·  16 位线性输入").font(.caption).opacity(0.65)
            line("输出与批量同步","square.and.arrow.up") { syncing = false; panel = .output }
        }
    }

    func choices(_ names:[String],selection:Binding<Int>)->some View {
        HStack(spacing:4) {
            ForEach(names.indices,id:\.self) { i in
                Button { selection.wrappedValue = i } label: {
                    Text(names[i]).font(.system(size:13,weight:.medium)).lineLimit(1)
                        .frame(maxWidth:.infinity).frame(height:34)
                        .background(i == selection.wrappedValue ? violet.opacity(0.23) : .white.opacity(0.06),
                                    in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain)
            }
        }
    }

    var modulePicker:some View {
        let all = DevelopSection.allCases
        return VStack(spacing:8) {
            heading("照片工具")
            ForEach(0..<((all.count+3)/4),id:\.self) { row in
                HStack(spacing:4) {
                    ForEach(0..<4,id:\.self) { col in
                        let i = row*4+col
                        if i<all.count {
                            sectionButton(all[i],width:65).frame(maxWidth:.infinity)
                        } else { Color.clear.frame(maxWidth:.infinity).frame(height:1) }
                    }
                }
            }
            Divider()
            line("输出与批量同步","square.and.arrow.up") { syncing = false; panel = .output }
            line("图层工作区","square.3.layers.3d") { switchMode(false) }
        }.padding(16)
    }

    var phoneStrip:some View {
        HStack(spacing:12) {
            Button { panel = .modules } label: {
                HStack(spacing:5) {
                    Glyph(name:"square.grid.2x2").foregroundStyle(violet)
                    Text("全部").font(.system(size:13,weight:.medium))
                }.frame(height:36)
            }.buttonStyle(.plain)
            Divider().frame(height:16)
            Button("自动") { autoLight() }.foregroundStyle(violet).font(.subheadline)
            Button {
                selectModule(.versions)
            } label: {
                HStack(spacing:4) {
                    Text("版本")
                    if !model.doc.active.snapshots.isEmpty { Text("\(model.doc.active.snapshots.count)") }
                }.font(.subheadline)
            }.buttonStyle(.plain)
            Spacer(minLength:0)
            Button { mobileHistogram.toggle() } label: {
                Glyph(name:"chart.bar.xaxis").foregroundStyle(mobileHistogram ? violet : Color.white)
            }.buttonStyle(.plain).accessibilityLabel("直方图")
            Button { expandedTools.toggle() } label: {
                Glyph(name:expandedTools ? "chevron.down" : "chevron.up").frame(width:32,height:36)
            }.buttonStyle(.plain).accessibilityLabel("展开控制区")
        }.padding(.horizontal,15).frame(height:39).background(rgb(0x22252a))
    }
}

struct AlignmentGrid:View {
    var body:some View {
        Canvas { ctx,size in
            var lines = Path()
            for n in 1..<8 {
                let x = size.width*CGFloat(n)/8, y = size.height*CGFloat(n)/8
                lines.move(to:CGPoint(x:x,y:0)); lines.addLine(to:CGPoint(x:x,y:size.height))
                lines.move(to:CGPoint(x:0,y:y)); lines.addLine(to:CGPoint(x:size.width,y:y))
            }
            ctx.stroke(lines,with:.color(.black.opacity(0.46)),lineWidth:1.6)
            ctx.stroke(lines,with:.color(.white.opacity(0.8)),lineWidth:0.65)
        }.allowsHitTesting(false)
    }
}

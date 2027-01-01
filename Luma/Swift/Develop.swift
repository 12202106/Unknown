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

    func topBar(width:CGFloat) -> some View {
        let full = width >= 700
        return HStack(spacing:full ? 12 : 1) {
            Button { panel = .file } label: {
                HStack(spacing:7) {
                    Glyph(name:"camera.aperture").foregroundStyle(violet)
                    if width >= 365 {
                        Text(full ? "Luma" : model.doc.name).font(.system(size:full ? 19 : 14,weight:.bold))
                            .lineLimit(1)
                    }
                    Image(systemName:"chevron.down").font(.caption2).opacity(0.7)
                }.frame(height:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("文件")
            if full {
                Divider().frame(height:20)
                Text(model.doc.name).font(.system(size:14,weight:.medium)).lineLimit(1)
                Spacer()
                HStack(spacing:3) {
                    modeButton(true)
                    modeButton(false)
                }.padding(3).glassEffect(.regular,in:Capsule())
            } else {
                Spacer(minLength:0)
                icon(developing ? "square.3.layers.3d" : "slider.horizontal.3",developing ? "图层工作区" : "调色工作区") { switchMode(!developing) }
            }
            if full { Spacer() }
            HStack(spacing:0) {
                icon("arrow.uturn.backward","撤销",disabled:model.past.isEmpty) { navigateHistory(false) }
                icon("arrow.uturn.forward","重做",disabled:model.future.isEmpty) { navigateHistory(true) }
                if developing {
                    icon("rectangle.split.2x1","对比原片") {
                        compare.toggle()
                        if compare { split = 0.5; model.fit(); eyedropper = false }
                    }.foregroundStyle(compare ? violet : Color.white)
                }
                if width >= 620 { icon("terminal","离线命令") { openConsole() } }
                if width >= 340 { icon("ellipsis","工作区菜单") { panel = .pro } }
            }
            exportControl
        }
        .padding(.horizontal,width<365 ? 6 : 12).frame(height:54)
        .background(rgb(0x17191d))
    }

    func navigateHistory(_ redo:Bool) {
        model.undo(redo)
        maskIndex = 0
        if section == .raw { rawTuning = model.doc.active.raw?.tuning ?? RawTuning() }
        if !model.doc.active.hasPhoto && developing { selectPhoto() }
        if !model.doc.active.hasPhoto { switchMode(false) }
    }

    func modeButton(_ color:Bool) -> some View {
        Button { switchMode(color) } label: {
            HStack(spacing:6) {
                Glyph(name:color ? "slider.horizontal.3" : "square.3.layers.3d")
                    .font(.system(size:14))
                Text(color ? "调色" : "图层").font(.system(size:14,weight:.semibold))
            }.frame(width:84,height:32)
                .foregroundStyle(color == developing ? Color.white : Color.white.opacity(0.68))
                .background(color == developing ? Color.white.opacity(0.17) : Color.clear,in:Capsule())
        }.buttonStyle(.plain)
    }

    @ViewBuilder func develop(size:CGSize) -> some View {
        let wide = size.width >= 780 || size.width > size.height
        let tall = size.height >= 670
        if hidePanels {
            stage.overlay(alignment:.bottom) {
                Button("显示面板") { hidePanels = false }.buttonStyle(.glass).padding()
            }
        } else if wide {
            HStack(spacing:0) {
                VStack(spacing:0) {
                    stage
                    info
                    if tall && size.width>=800 { looksStrip }
                }.padding(.horizontal,8)
                VStack(spacing:0) {
                    sideMenus
                    Divider()
                    if tall { histogramPanel.padding(.horizontal,14).padding(.vertical,9); Divider() }
                    ScrollView { modules(compact:false) }.id(section)
                }
                .frame(width:min(326,size.width*0.36))
                .background(rgb(0x1c1e22))
                ScrollView {
                    VStack(spacing:3) {
                        ForEach(DevelopSection.allCases,id:\.self) { item in sectionButton(item,width:60) }
                    }.padding(.vertical,8)
                }.frame(width:62).background(rgb(0x121418))
            }
        } else {
            VStack(spacing:0) {
                stage.overlay(alignment:.topTrailing) {
                    if mobileHistogram { smallHistogram }
                }
                phoneStrip
                ScrollView { modules(compact:true) }.id(section)
                    .frame(height:expandedTools ? size.height*0.49 : section == .curve ? min(259,size.height*0.4) : max(135,min(270,size.height*0.285)))
                    .background(rgb(0x1b1d21))
                Divider()
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:0) {
                        ForEach(DevelopSection.allCases,id:\.self) { item in
                            sectionButton(item,width:max(53,size.width/7.5))
                        }
                    }
                }.frame(height:66).background(rgb(0x131519))
            }
        }
    }

    func sectionButton(_ item:DevelopSection,width:CGFloat) -> some View {
        Button { selectModule(item) } label: {
            VStack(spacing:5) {
                Glyph(name:item.symbol).font(.system(size:20)).frame(height:24)
                Text(item.rawValue).font(.system(size:11,weight:.medium))
            }.frame(width:width-4,height:58)
                .foregroundStyle(section == item ? violet : Color.white.opacity(0.75))
                .background(section == item ? violet.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:12))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).frame(width:width)
    }

    var histogramPanel:some View {
        VStack(spacing:7) {
            HStack {
                Text("直方图").font(.system(size:12,weight:.medium))
                Spacer()
                Text("RGB   ·   8 bit").font(.system(size:11,design:.monospaced)).opacity(0.65)
            }
            if let output = PhotoCache.shared.render(displayDoc.active,scale:0.5,fast:quickProof,warnings:clipWarning && !compare) {
                Histogram(bins:output.bins)
            } else {
                Text("此层没有可统计的像素").font(.caption)
            }
        }
    }

    func modules(compact:Bool) -> some View {
        VStack(alignment:.leading,spacing:10) {
            if section != .curve {
            HStack(spacing:12) {
                Text(section.rawValue).font(.system(size:16,weight:.semibold))
                Spacer()
                if section == .light {
                    if !compact { Button("自动") { autoLight() }.foregroundStyle(violet) }
                    Button(clipWarning ? "关闭警告" : "剪切警告") { clipWarning.toggle(); compare = false }
                        .foregroundStyle(clipWarning ? violet : .white.opacity(0.78))
                    Button { selectModule(.curve) } label: {
                        HStack(spacing:4) { Glyph(name:"chart.xyaxis.line"); Text("曲线") }
                    }
                }
                if ![DevelopSection.local,.heal,.looks,.versions,.raw].contains(section) {
                    Button("重置") { resetSection() }.foregroundStyle(.white.opacity(0.7))
                }
            }.font(.system(size:13,weight:.medium)).frame(height:30)
            }
            Group {
                switch section {
                case .light: lightTools
                case .curve: curveEditor(compact:compact)
                case .color: colorTools
                case .mixer: mixerTools
                case .wheels: wheelTools
                case .local: localTools
                case .heal: healTools
                case .looks: presetTools
                case .effects: effectTools
                case .detail: detailTools
                case .optics: opticsTools
                case .versions: versionTools
                case .profile: profileTools
                case .calibration: calibrationTools
                case .focus: focusTools
                case .raw: rawTools
                }
            }.disabled(!model.doc.active.editable)
            if !model.doc.active.editable {
                Text("请先在图层面板显示并解锁照片").font(.caption).foregroundStyle(.orange)
            }
            if !compact && section != .light { Divider() }
            if !compact && section == .light {
                Divider()
                curveEditor(compact:false)
            }
        }.padding(.horizontal,compact ? 19 : 15).padding(.vertical,12)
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
                Text("红色表示高光溢出，蓝色表示暗部堵塞").font(.caption).foregroundStyle(violet)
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

    var body:some View {
        VStack(spacing:0) {
            HStack {
                Text(label)
                Spacer()
                Text(formatter?(value) ?? (range.upperBound == 4 ? String(format:"%+.2f",value) : "\(Int((value*100).rounded()))"))
                    .monospacedDigit().foregroundStyle(value == 0 ? .white.opacity(0.75) : violet)
            }.font(.system(size:13,weight:.medium))
            GeometryReader { g in
                let width = max(1,g.size.width-16)
                let t = CGFloat((value-range.lowerBound)/(range.upperBound-range.lowerBound))
                ZStack(alignment:.leading) {
                    if colors.isEmpty {
                        Capsule().fill(Color.white.opacity(0.25)).frame(width:width,height:2).offset(x:8)
                        Rectangle().fill(.white.opacity(0.55)).frame(width:1,height:9).offset(x:g.size.width/2)
                    } else {
                        LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing)
                            .frame(width:width,height:4).clipShape(Capsule()).offset(x:8)
                    }
                    Circle().fill(rgb(0x20242a)).frame(width:15,height:15)
                        .overlay(Circle().stroke(.white,lineWidth:2.5)).offset(x:width*t)
                }.frame(width:g.size.width,height:27,alignment:.leading).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:1).onChanged { v in
                    let a = min(1,max(0,Double((v.location.x-8)/width)))
                    changed(((range.lowerBound+a*(range.upperBound-range.lowerBound))*100).rounded()/100)
                }.onEnded { _ in ended() })
                .onTapGesture(count:2) { changed(range.lowerBound > 0 ? range.lowerBound : 0); ended() }
            }.frame(height:27)
        }.accessibilityLabel(label)
    }
}

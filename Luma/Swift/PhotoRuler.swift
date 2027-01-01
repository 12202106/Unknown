import SwiftUI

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

// Keep scrolling in SwiftUI so momentum, touch cancellation and VoiceOver
// do not depend on a custom drag recognizer.
struct PhotoRuler: View {
    let dial: PhotoDial
    let value: Double
    let changed: (Double) -> Void
    let ended: () -> Void
    @State private var center: Int?
    @State private var scrolling = false
    @State private var moved = false
    @State private var feedback = false
    private var current: Int { Int((value*dial.steps).rounded()) }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                LazyHStack(spacing:0) {
                    ForEach(dial.ticks,id:\.self) { n in
                        Capsule()
                            .fill(n == 0 ? Color.primary : Color.secondary.opacity(n % 5 == 0 ? 1 : 0.65))
                            .frame(width:n == 0 ? 2 : 1.5,height:n % 5 == 0 ? 21 : 13)
                            .frame(width:8,height:44)
                            .id(n)
                    }
                }.scrollTargetLayout()
            }
            .safeAreaPadding(.horizontal,max(0,geo.size.width/2-4))
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(limitBehavior:.never))
            .scrollPosition(id:$center,anchor:.center)
            .mask(LinearGradient(colors:[.clear,.black,.black,.black,.black,.clear],
                                 startPoint:.leading,endPoint:.trailing))
            .overlay { Capsule().fill(studioTint).frame(width:3,height:34).allowsHitTesting(false) }
            .onAppear { center = current }
            .onChange(of:current) { _,n in if !scrolling { center = n } }
            .onScrollPhaseChange { _,phase in
                if phase == .interacting { scrolling = true }
                if phase == .idle { finish() }
            }
            .onChange(of:center) { old,n in
                guard scrolling,let n,n != current else { return }
                if n == 0 || (old ?? n) * n < 0 { feedback.toggle() }
                moved = true
                changed(Double(n)/dial.steps)
            }
            .onDisappear { finish() }
        }
        .frame(height:44)
        .environment(\.layoutDirection,.leftToRight)
        .sensoryFeedback(.selection,trigger:feedback)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(dial.rawValue)
        .accessibilityValue(dial.display(value))
        .accessibilityAdjustableAction { direction in
            let next = current + (direction == .increment ? 1 : -1)
            if dial.ticks.contains(next) { changed(Double(next)/dial.steps); ended() }
        }
    }

    private func finish() {
        scrolling = false
        if moved { moved = false; ended() }
    }
}

extension Studio {
    var adjustmentDeck: some View {
        VStack(spacing:2) {
            HStack {
                Button("调整工具",systemImage:"square.grid.2x2") { panel = .modules }
                Button("自动调光",systemImage:"wand.and.stars") { autoLight() }
                Spacer(minLength:0)
                valueButton(adjustment)
                Spacer(minLength:0)
                Button("直方图",systemImage:"chart.bar.xaxis") { mobileHistogram.toggle() }
                    .foregroundStyle(mobileHistogram ? studioTint : .primary)
                Button("展开参数",systemImage:"chevron.up") {
                    withAnimation(reduceMotion ? nil : .snappy) { expandedTools = true }
                }
            }
            .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
            .padding(.horizontal,16).frame(minHeight:44)
            dialRow(PhotoDial.photo,active:adjustment)
            ruler(adjustment)
        }
        .simultaneousGesture(DragGesture(minimumDistance:28).onEnded { gesture in
            if gesture.translation.height < -42 && abs(gesture.translation.width) < 25 {
                withAnimation(reduceMotion ? nil : .snappy) { expandedTools = true }
            }
        })
    }

    var cropDesk: some View {
        VStack(spacing:5) {
            HStack(spacing:12) {
                aspectMenu.buttonStyle(.glass)
                Spacer()
                Button("清除选区",systemImage:"arrow.counterclockwise") { model.selection = nil }
                    .labelStyle(.iconOnly).buttonStyle(.glass)
                Button("裁剪") { model.crop() }
                    .buttonStyle(.glassProminent).disabled(model.selection == nil)
            }.padding(.horizontal,16)
            if model.doc.active.hasPhoto {
                valueButton(geometryDial)
                dialRow(PhotoDial.crop,active:geometryDial)
                ruler(geometryDial)
            } else {
                Text("在画布上拖出裁剪范围").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func dialRow(_ choices:[PhotoDial],active:PhotoDial) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing:12) {
                    ForEach(choices,id:\.self) { item in
                        let value = model.doc.active.grade[keyPath:item.key]
                        let amount = min(1,abs(value)*item.steps/Double(item.ticks.upperBound))
                        Button {
                            if item == active {
                                if value != 0 { setDial(item,to:0); editEnd() }
                            } else if item.section == .optics {
                                geometryDial = item
                            } else {
                                adjustment = item
                                selectModule(item.section)
                            }
                        } label: {
                            Image(systemName:item.symbol).font(.title3.weight(.medium))
                                .rotationEffect(.degrees(item == .horizontal ? 90 : 0))
                                .frame(width:48,height:48)
                                .foregroundStyle(item == active ? studioTint : Color.primary)
                                .overlay {
                                    Circle().trim(from:0,to:amount)
                                        .stroke(studioTint,style:StrokeStyle(lineWidth:2.5,lineCap:.round))
                                        .rotationEffect(.degrees(-90))
                                }
                        }
                        .buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.mini)
                        .id(item)
                        .accessibilityLabel(item.rawValue)
                        .accessibilityValue(item.display(value))
                        .accessibilityAddTraits(item == active ? .isSelected : [])
                    }
                }.padding(.vertical,5)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal,18,for:.scrollContent)
            .defaultScrollAnchor(.center,for:.alignment)
            .onChange(of:active,initial:true) { old,item in
                withAnimation(old == item || reduceMotion ? nil : .snappy) { reader.scrollTo(item,anchor:.center) }
            }
        }.frame(height:66)
    }

    private func valueButton(_ item:PhotoDial) -> some View {
        let value = model.doc.active.grade[keyPath:item.key]
        return Button {
            numberString = item.number(value)
            enteringNumber = true
        } label: {
            VStack(spacing:1) {
                Text(item.rawValue).font(.caption.weight(.medium))
                Text(item.display(value)).font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(value == 0 ? .primary : studioTint)
            }.lineLimit(1).frame(minWidth:84,minHeight:44)
        }
        .buttonStyle(.plain)
        .alert(item.rawValue,isPresented:$enteringNumber) {
            TextField("数值",text:$numberString).keyboardType(.numbersAndPunctuation)
            Button("取消",role:.cancel) {}
            Button("设定") {
                if let input = item.input(numberString) { setDial(item,to:input); editEnd() }
            }.disabled(item.input(numberString) == nil)
        } message: {
            Text("\(item.number(Double(item.ticks.lowerBound)/item.steps)) 至 \(item.number(Double(item.ticks.upperBound)/item.steps))")
        }
    }

    private func ruler(_ dial:PhotoDial) -> some View {
        PhotoRuler(dial:dial,value:model.doc.active.grade[keyPath:dial.key],
                   changed:{ setDial(dial,to:$0) },ended:editEnd)
            .id(dial).padding(.horizontal,10)
            .disabled(!model.doc.active.editable)
    }

    private func setDial(_ item:PhotoDial,to value:Double) {
        guard model.doc.active.editable, model.doc.active.grade[keyPath:item.key] != value else { return }
        editStart(item.rawValue)
        model.doc.active.grade[keyPath:item.key] = value
    }
}

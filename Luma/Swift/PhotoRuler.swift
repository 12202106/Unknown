import SwiftUI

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
        VStack(spacing:PhoneControls.spacing) {
            HStack(spacing:0) {
                Button { panel = .modules } label: {
                    HStack(spacing:5) {
                        Text(section.rawValue).font(.subheadline.weight(.medium))
                        Image(systemName:"chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                    }.frame(minWidth:50,minHeight:44)
                }.accessibilityLabel("调整工具，"+section.rawValue)
                Button { autoLight() } label: {
                    Image(systemName:"wand.and.stars").frame(width:44,height:44)
                }.disabled(!model.doc.active.editable).accessibilityLabel("自动调光")
                Spacer(minLength:0)
                Button { mobileHistogram.toggle() } label: {
                    Image(systemName:"chart.bar.xaxis").frame(width:44,height:44)
                        .foregroundStyle(mobileHistogram ? studioTint : Color.primary)
                }.accessibilityLabel("直方图").accessibilityValue(mobileHistogram ? "开启" : "关闭")
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { expandedTools = true }
                } label: {
                    Image(systemName:"chevron.up").frame(width:44,height:44)
                }.accessibilityLabel("展开参数")
            }
            .buttonStyle(.plain).font(.body.weight(.medium))
            .padding(.leading,18).padding(.trailing,8)
            .frame(height:PhoneControls.heading)
            .overlay { valueButton(adjustment) }
            dialRow(PhotoDial.photo,active:adjustment)
            ruler(adjustment).frame(height:PhoneControls.actions)
        }
        .simultaneousGesture(DragGesture(minimumDistance:28).onEnded { gesture in
            if gesture.translation.height < -42 && abs(gesture.translation.width) < 25 {
                withAnimation(reduceMotion ? nil : .snappy) { expandedTools = true }
            }
        })
    }

    // Use the same three rows as Adjust. In portrait the readout shares
    // the first row with the aspect and commit actions.
    var phoneCropDesk: some View {
        VStack(spacing:PhoneControls.spacing) {
            GeometryReader { proxy in
                let narrow = proxy.size.width < 370
                cropActions(compact:narrow)
                    .frame(maxHeight:.infinity)
                    .overlay {
                        if model.doc.active.hasPhoto { valueButton(geometryDial) }
                    }
            }.frame(height:PhoneControls.heading)
            if model.doc.active.hasPhoto {
                dialRow(PhotoDial.crop,active:geometryDial)
                ruler(geometryDial).frame(height:PhoneControls.actions)
            } else {
                cropHint.frame(maxHeight:.infinity)
            }
        }
    }

    var cropDesk: some View {
        VStack(spacing:5) {
            cropActions(compact:false)
            if model.doc.active.hasPhoto {
                valueButton(geometryDial)
                dialRow(PhotoDial.crop,active:geometryDial)
                ruler(geometryDial)
            } else {
                cropHint
            }
        }
    }

    private var cropHint: some View {
        Text("拖动边框或四角调整裁剪范围").font(.subheadline).foregroundStyle(.secondary)
    }

    private func cropActions(compact:Bool) -> some View {
        HStack(spacing:6) {
            if compact { aspectMenu.labelStyle(.iconOnly).tint(.primary) }
            else { aspectMenu.tint(.primary) }
            Spacer(minLength:0)
            Button {
                cropAspect = 0
                pendingCrop = nil
                model.fit()
            } label: {
                Image(systemName:"arrow.counterclockwise").frame(width:44,height:44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("重置裁剪框")
            if compact {
                Button("完成",systemImage:"checkmark") { commitCrop() }
                    .labelStyle(.iconOnly).buttonStyle(.glassProminent)
            } else {
                Button("完成") { commitCrop() }.buttonStyle(.glassProminent).foregroundStyle(.black)
            }
        }.padding(.horizontal,compact ? 10 : 16)
    }

    private func dialRow(_ choices:[PhotoDial],active:PhotoDial) -> some View {
        GeometryReader { proxy in
            let width = max(0,proxy.size.width - 32)
            let count = max(3,Int(width / 64))
            let cell = min(76, floor(width / CGFloat(count)))
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing:0) {
                        ForEach(choices,id:\.self) { item in
                            dialButton(item,active:active,width:cell)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .padding(.horizontal,16)
                .defaultScrollAnchor(.center,for:.alignment)
                .onChange(of:active,initial:true) { old,item in
                    withAnimation(old == item || reduceMotion ? nil : .snappy) {
                        reader.scrollTo(item,anchor:.center)
                    }
                }
            }
        }
        .frame(height:PhoneControls.dials)
        .sensoryFeedback(.selection,trigger:active)
    }

    private func dialButton(_ item: PhotoDial, active: PhotoDial, width: CGFloat) -> some View {
        let value = model.doc.active.grade[keyPath:item.key]
        let amount = min(1,abs(value)*item.steps/Double(item.ticks.upperBound))
        let selected = item == active
        return Button {
            if selected {
                if value != 0 { setDial(item,to:0); editEnd() }
            } else if item.section == .optics {
                geometryDial = item
            } else {
                adjustment = item
                selectModule(item.section)
            }
        } label: {
            VStack(spacing:3) {
                Image(systemName:item.symbol)
                    .font(.title3.weight(.medium))
                    .rotationEffect(.degrees(item == .horizontal ? 90 : 0))
                    .frame(width:40,height:40)
                    .background {
                        if selected {
                            Color.clear
                                .glassEffect(.regular.interactive(),in:.circle)
                                .glassEffectID("currentDial",in:glassIDs)
                        }
                    }
                    .overlay {
                        Circle().trim(from:0,to:amount)
                            .stroke(studioTint,style:StrokeStyle(lineWidth:2,lineCap:.round))
                            .rotationEffect(.degrees(-90))
                    }
                Text(item.rawValue).font(.caption2.weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.72)
            }
            .foregroundStyle(selected ? studioTint : Color.primary.opacity(0.78))
            .frame(width:width,height:PhoneControls.dials)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(item)
        .animation(reduceMotion ? nil : .snappy(duration:0.22),value:selected)
        .accessibilityLabel(item.rawValue)
        .accessibilityValue(item.display(value))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func valueButton(_ item:PhotoDial) -> some View {
        let value = model.doc.active.grade[keyPath:item.key]
        return Button {
            numberString = item.number(value)
            enteringNumber = true
        } label: {
            Text(item.display(value)).font(.headline.monospacedDigit())
                .foregroundStyle(value == 0 ? .primary : studioTint)
                .lineLimit(1).minimumScaleFactor(0.75).frame(width:88,height:44)
                .contentShape(Rectangle())
                .accessibilityLabel(item.rawValue+"，"+item.display(value))
                .accessibilityHint("轻点输入数值")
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

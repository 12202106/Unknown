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
            .padding(.horizontal,16).frame(height:PhoneControls.heading)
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
            if compact { aspectMenu.labelStyle(.iconOnly).buttonStyle(.glass) }
            else { aspectMenu.buttonStyle(.glass) }
            Spacer(minLength:0)
            Button("重置裁剪框",systemImage:"arrow.counterclockwise") {
                cropAspect = 0
                pendingCrop = nil
                model.fit()
            }
            .labelStyle(.iconOnly).buttonStyle(.glass)
            if compact {
                Button("完成",systemImage:"checkmark") { commitCrop() }
                    .labelStyle(.iconOnly).buttonStyle(.glassProminent)
            } else {
                Button("完成") { commitCrop() }.buttonStyle(.glassProminent)
            }
        }.padding(.horizontal,compact ? 10 : 16)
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
        }.frame(height:PhoneControls.dials)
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

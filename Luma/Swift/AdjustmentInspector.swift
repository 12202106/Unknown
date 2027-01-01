import SwiftUI

extension Studio {
    private var canReset: Bool {
        ![DevelopSection.local,.heal,.looks,.versions,.raw,.curve].contains(section)
    }

    func mobileAdjustments(height:CGFloat) -> some View {
        let quick = !expandedTools && PhotoDial.photo.contains(where:{ $0.section == section })
        let limit = min(expandedTools ? 450 : 300, max(148,height * (expandedTools ? 0.56 : 0.41)))
        return GlassEffectContainer(spacing:10) {
            if quick {
                adjustmentDeck
            } else {
                VStack(spacing:4) {
                    adjustmentHeading(mobile:true)
                    adjustmentBody(compact:true)
                }
                .padding(.horizontal,18).padding(.vertical,10)
                .frame(height:limit,alignment:.top)
                .glassEffect(.regular,in:.rect(cornerRadius:32))
                .glassEffectID("adjustments",in:glassIDs)
                .padding(.horizontal,12)
            }
        }
    }

    @ViewBuilder private func adjustmentHeading(mobile:Bool) -> some View {
        HStack(spacing:8) {
            Menu {
                ForEach(DevelopSection.allCases,id:\.self) { item in
                    Button { selectModule(item) } label: {
                        Label(item.rawValue,systemImage:item == section ? "checkmark" : item.symbol)
                    }
                }
            } label: {
                HStack(spacing:6) {
                    Image(systemName:section.symbol)
                    Text(section.rawValue)
                    Image(systemName:"chevron.up.chevron.down").font(.caption2.bold())
                }.foregroundStyle(.primary).font(.headline).frame(minHeight:40)
            }.accessibilityLabel("调整工具，"+section.rawValue)
            Spacer(minLength:0)
            if section == .light {
                Button("自动调光",systemImage:"wand.and.stars") { autoLight() }
                    .disabled(!model.doc.active.editable)
            }
            if mobile {
                Button("直方图",systemImage:"chart.bar.xaxis") { mobileHistogram.toggle() }
                    .foregroundStyle(mobileHistogram ? studioTint : Color.primary)
            }
            Menu {
                Button("全部调整工具",systemImage:"square.grid.2x2") { panel = .modules }
                if canReset {
                    Button("重置"+section.rawValue,systemImage:"arrow.counterclockwise") { resetSection() }
                        .disabled(!model.doc.active.editable)
                }
                Toggle("剪切警告",isOn:$clipWarning)
                if !mobile { Toggle("直方图",isOn:$showScope) }
                Button("版本",systemImage:"clock.arrow.circlepath") { selectModule(.versions) }
                Button("裁剪",systemImage:"crop") { changeTab(.crop) }
                Button("命令",systemImage:"terminal") { openConsole() }
                Button("专注画布",systemImage:"viewfinder") { toggleFocus() }
            } label: { Label("更多调整选项",systemImage:"ellipsis.circle") }
            if mobile {
                Button(expandedTools ? "收起" : "展开",systemImage:expandedTools ? "chevron.down" : "chevron.up") {
                    withAnimation(reduceMotion ? nil : .snappy) {
                        if !PhotoDial.photo.contains(where:{ $0.section == section }) {
                            selectModule(adjustment.section)
                            expandedTools = false
                        } else { expandedTools.toggle() }
                    }
                }.contentTransition(.symbolEffect(.replace))
            }
        }
        .labelStyle(.iconOnly).buttonStyle(.plain).font(.body.weight(.medium))
        .buttonBorderShape(.circle).frame(height:40)
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    func adjustmentInspector(tall:Bool) -> some View {
        GlassEffectContainer(spacing:10) {
            VStack(spacing:16) {
                if showScope && tall {
                    VStack(spacing:9) {
                        HStack {
                            Text("直方图").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("RGB   ·   8 bit").font(.caption.monospaced()).foregroundStyle(.secondary)
                            Button("剪切警告",systemImage:"exclamationmark.triangle") { clipWarning.toggle(); compare = false }
                                .labelStyle(.iconOnly).foregroundStyle(clipWarning ? studioTint : .primary)
                        }
                        if let output = PhotoCache.shared.render(displayDoc.active,scale:0.5,fast:quickProof) {
                            Histogram(bins:output.bins,height:74)
                        }
                    }.padding(16)
                        .glassEffect(.regular,in:.rect(cornerRadius:28))
                        .glassEffectID("scope",in:glassIDs)
                }
                VStack(spacing:6) {
                    adjustmentHeading(mobile:false)
                    Divider()
                    adjustmentBody(compact:false)
                }
                .padding(.horizontal,18).padding(.vertical,10)
                .glassEffect(.regular,in:.rect(cornerRadius:30))
                .glassEffectID("adjustments",in:glassIDs)
            }
        }
    }

    @ViewBuilder private func adjustmentBody(compact:Bool) -> some View {
        if section == .curve && model.doc.active.editable {
            // Keep the entire graph touchable without competing with a scroll gesture.
            // Very short windows and large Dynamic Type still get every control.
            ViewThatFits(in:.vertical) {
                curveEditor()
                ScrollView { curveEditor().frame(minHeight:260) }
            }
            .frame(maxHeight:.infinity,alignment:.top)
            .padding(.vertical,4)
        } else {
            ScrollView {
                moduleContent(compact:compact)
                    .padding(.top,compact ? 0 : 8).padding(.bottom,8)
            }
            .id(section)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func moduleContent(compact:Bool) -> some View {
        VStack(alignment:.leading,spacing:12) {
            if !model.doc.active.editable {
                Label("请在图层中显示并解锁照片",systemImage:"lock").font(.caption).foregroundStyle(.orange)
            }
            switch section {
            case .light: lightTools
            case .curve: curveEditor()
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
            if !compact && section == .light {
                Divider()
                curveEditor(embedded:true)
            }
        }.disabled(!model.doc.active.editable)
    }

    var sectionRail: some View {
        ScrollViewReader { scroll in
            ScrollView(.vertical) {
                VStack(spacing:4) {
                    ForEach(DevelopSection.allCases,id:\.self) { item in
                        Button { selectModule(item) } label: {
                            VStack(spacing:4) {
                                Image(systemName:item.symbol).font(.title3)
                                Text(item.rawValue).font(.caption2.weight(.medium))
                            }.frame(width:52,height:58).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(section == item ? studioTint : Color.primary)
                        .background {
                            if section == item {
                                RoundedRectangle(cornerRadius:21)
                                    .fill(.white.opacity(0.15))
                                    .matchedGeometryEffect(id:"selectedSection",in:glassIDs)
                            }
                        }
                        .accessibilityAddTraits(item == section ? .isSelected : [])
                        .id(item)
                    }
                }.padding(5)
            }.scrollIndicators(.hidden)
                .onChange(of:section,initial:true) { _,new in
                    withAnimation(reduceMotion ? nil : .snappy) { scroll.scrollTo(new,anchor:.center) }
                }
        }
        .frame(width:62)
        .glassEffect(.regular,in:.rect(cornerRadius:31))
    }
}

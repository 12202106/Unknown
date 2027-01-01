import SwiftUI
import Foundation

extension Studio {
    var mixerTools:some View {
        let c = rgb(Mixer.chips[currentBand])
        return VStack(alignment:.leading,spacing:10) {
            if section == .mixer { dropperControl }
            HStack(spacing:1) {
                ForEach(0..<8,id:\.self) { i in
                    Button { currentBand = i } label: {
                        Circle().fill(rgb(Mixer.chips[i])).frame(width:21,height:21)
                            .overlay(Circle().stroke(.white,lineWidth:i == currentBand ? 2 : 0))
                            .frame(maxWidth:.infinity).frame(height:32).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(Mixer.names[i])
                }
            }
            level("色相",\.mix.bands[currentBand].hue,
                  colors:[rgb(Mixer.chips[(currentBand+7)%8]),c,rgb(Mixer.chips[(currentBand+1)%8])])
            level("饱和度",\.mix.bands[currentBand].saturation,colors:[.gray,c])
            level("明亮度",\.mix.bands[currentBand].luminance,colors:[.black,c,.white])
            Button("重置"+Mixer.names[currentBand]+"色通道") {
                model.checkpoint("重置混色通道")
                model.doc.active.grade.mix.bands[currentBand] = Band()
            }.font(.caption)
        }
    }

    var wheelTools:some View {
        let point = model.doc.active.grade.mix.wheels[wheel]
        return VStack(spacing:14) {
            choices(["阴影","中间调","高光"],selection:$wheel)
            ColorWheel(point:point,move:{ newPoint in
                editStart("三向颜色分级")
                model.doc.active.grade.mix.wheels[wheel] = newPoint
            },end:editEnd)
            let degrees = Int(atan2(-point.y,point.x)*180 / .pi)
            Text("色相  \((degrees+360)%360)°     饱和度  \(Int(100*hypot(point.x,point.y)))")
                .font(.caption.monospacedDigit())
            Button("重置当前色轮") {
                model.checkpoint("重置色轮")
                model.doc.active.grade.mix.wheels[wheel] = .zero
            }.font(.caption)
        }
    }

    var appliedLook: LookAdjustment? {
        guard let edit = lookAdjustment, edit.matches(model.doc.active) else { return nil }
        return edit
    }

    var looksStrip:some View {
        let current = appliedLook
        return ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:10) {
                ForEach(Look.builtins+savedLooks) { look in
                    lookButton(look,current:current)
                }
            }
            .scrollTargetLayout().padding(.vertical,6)
        }
        .contentMargins(.horizontal,16,for:.scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .frame(height:96)
    }

    func applyLook(_ look:Look) {
        guard model.doc.active.editable else { return }
        if sliderActive { editEnd() }
        let active = model.doc.active
        let before = appliedLook
        let next = look.id != "base" && Look.builtins.contains(look)
            ? LookAdjustment(layerID:active.id,source:before?.source ?? active.grade,look:look) : nil
        let grade = next?.result ?? (look.id == "base" ? (before?.source ?? Grade()) : look.grade)
        if grade != active.grade {
            model.checkpoint("预设 · "+look.name)
            model.doc.active.grade = grade
        }
        lookAdjustment = next
    }

    private func lookButton(_ look:Look,current:LookAdjustment?) -> some View {
        var base = model.doc.active.ungraded
        let source = current?.source ?? model.doc.active.grade
        if look.id == "base" {
            base.grade = current?.source ?? Grade()
        } else if Look.builtins.contains(look) {
            base.grade = LookAdjustment(layerID:base.id,source:source,look:look).result
        } else {
            base.grade = look.grade
        }
        let isActive = current.map { $0.look.id == look.id } ?? (model.doc.active.grade == look.grade)
        let name = look.id == "base" && current != nil && source != Grade() ? "应用前" : look.name
        return Button { applyLook(look) } label: {
            VStack(spacing:5) {
                Group {
                    if let proof = PhotoCache.shared.render(base,scale:0.04,thumbnail:true) {
                        proof.image.scaledToFill()
                    } else {
                        Plane(layer:base,scale:0.06)
                    }
                }
                .frame(width:64,height:60).clipShape(RoundedRectangle(cornerRadius:7))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(isActive ? studioTint : .clear,lineWidth:2))
                Text(name).font(.caption2.weight(.medium)).foregroundStyle(isActive ? studioTint : Color.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder var lookAmount: some View {
        if let current = appliedLook {
            HStack(spacing:8) {
                Slider(value:Binding(get:{ current.amount },set:{ amount in
                    guard var edit = appliedLook, edit.layerID == current.layerID,
                          edit.look.id == current.look.id, model.doc.active.editable else { return }
                    guard edit.amount != amount else { return }
                    editStart("滤镜强度")
                    edit.amount = amount
                    model.doc.active.grade = edit.result
                    lookAdjustment = edit
                }),in:0...1,step:0.01,onEditingChanged:{ editing in
                    if !editing && sliderActive { editEnd() }
                })
                .tint(.primary).controlSize(.small)
                .accessibilityLabel(current.look.name+"强度")
                Text(current.amount,format:.percent.precision(.fractionLength(0)))
                    .font(.footnote.monospacedDigit()).frame(minWidth:40,alignment:.trailing)
            }.disabled(!model.doc.active.editable)
        }
    }

    func saveLook() {
        if savedLooks.count >= 12 { savedLooks.removeFirst() }
        savedLooks.append(Look(id:UUID().uuidString,name:"自定 \(nextLook)",grade:model.doc.active.grade))
        nextLook += 1
        persistLooks()
    }

    var presetTools:some View {
        VStack(spacing:8) {
            looksStrip
            lookAmount
            line("存为自定预设","plus") {
                saveLook()
            }
            line("复制调色参数","square.on.square") { copiedGrade = model.doc.active.grade }
            line("粘贴到当前层","slider.horizontal.3") {
                if let grade = copiedGrade {
                    model.checkpoint("粘贴调色")
                    model.doc.active.grade = grade
                }
            }.disabled(copiedGrade == nil)
            ForEach(savedLooks) { look in
                HStack {
                    Button(look.name) {
                        model.checkpoint(look.name)
                        model.doc.active.grade = look.grade
                    }
                    Spacer()
                    icon("trash","删除预设") {
                        savedLooks.removeAll { $0.id == look.id }
                        persistLooks()
                    }
                }
            }
        }
    }

    func persistLooks() {
        UserDefaults.standard.set(try? JSONEncoder().encode(savedLooks),forKey:"looks")
        UserDefaults.standard.set(nextLook,forKey:"nextLook")
    }
}

struct ColorWheel: View {
    var point: CGPoint
    var move: (CGPoint)->Void
    var end: ()->Void
    var body:some View {
        ZStack {
            Circle().fill(AngularGradient(colors:[.red,.purple,.blue,.cyan,.green,.yellow,.red],center:.center))
            Circle().fill(RadialGradient(colors:[rgb(0x999999),.clear],center:.center,startRadius:0,endRadius:94))
            Circle().stroke(.white.opacity(0.23),lineWidth:1).frame(width:96,height:96)
            Circle().fill(.white).frame(width:4,height:4)
            Circle().stroke(.white,lineWidth:3).frame(width:16,height:16)
                .shadow(color:.black,radius:2)
                .offset(x:point.x*94,y:point.y*94)
        }.frame(width:188,height:188)
        .contentShape(Circle())
        .highPriorityGesture(DragGesture(minimumDistance:0).onChanged { event in
            let x = event.location.x-94, y = event.location.y-94
            let d = max(94,hypot(x,y))
            move(CGPoint(x:x/d,y:y/d))
        }.onEnded { _ in end() })
    }
}

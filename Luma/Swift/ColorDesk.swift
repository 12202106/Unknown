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
            HStack {
                ForEach(0..<3,id:\.self) { n in
                    Button { wheel = n } label: {
                        Text(["阴影","中间调","高光"][n]).font(.subheadline)
                            .frame(maxWidth:.infinity).frame(height:32)
                            .background(wheel == n ? violet.opacity(0.2) : .clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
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

    var looksStrip:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:8) {
                ForEach(Look.builtins+savedLooks) { look in lookButton(look) }
            }.padding(.vertical,6).padding(.horizontal,3)
        }.frame(height:96)
    }

    func lookButton(_ look:Look) -> some View {
        var base = model.doc.active.ungraded
        base.grade = look.grade
        let isActive = model.doc.active.grade == look.grade
        return Button {
            guard model.doc.active.editable else { return }
            model.checkpoint("预设 · "+look.name)
            model.doc.active.grade = look.grade
        } label: {
            VStack(spacing:4) {
                Group {
                    if let proof = PhotoCache.shared.render(base,scale:0.04,thumbnail:true) {
                        proof.image.scaledToFill()
                    } else {
                        Plane(layer:base,scale:0.06)
                    }
                }.frame(width:66,height:57).clipShape(RoundedRectangle(cornerRadius:6))
                    .overlay(RoundedRectangle(cornerRadius:6).stroke(isActive ? violet : .clear,lineWidth:2))
                Text(look.name).font(.caption2).foregroundStyle(isActive ? violet : .white)
            }
        }.buttonStyle(.plain)
    }

    var presetTools:some View {
        VStack(spacing:8) {
            looksStrip
            line("存为自定预设","plus") {
                if savedLooks.count >= 12 { savedLooks.removeFirst() }
                savedLooks.append(Look(id:UUID().uuidString,name:"自定 \(nextLook)",grade:model.doc.active.grade))
                nextLook += 1
                persistLooks()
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
        #if os(iOS)
        UserDefaults.standard.set(try? JSONEncoder().encode(savedLooks),forKey:"looks")
        UserDefaults.standard.set(nextLook,forKey:"nextLook")
        #endif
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

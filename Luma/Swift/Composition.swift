import SwiftUI
import Foundation

extension Studio {
    var renamePanel: some View {
        VStack(spacing:14) {
            heading("重命名图层")
            TextField("图层名称",text:$renameValue).textFieldStyle(.roundedBorder)
            Button("完成") {
                model.checkpoint("重命名图层")
                model.doc.active.alias = String(renameValue.prefix(64))
                panel = nil
            }.buttonStyle(.glassProminent).disabled(renameValue.isEmpty)
        }.padding(18)
    }

    func copySelection() {
        guard let region = model.selection else { model.notice = "先在照片上画出选区"; return }
        guard model.doc.layers.count < 32 else { model.notice = "最多支持 32 个图层"; return }
        var layer = model.doc.active
        guard layer.maskRegion == nil || layer.maskOff else {
            model.notice = "该层已有蒙版，请先在变换面板停用蒙版"; return
        }
        layer.id = UUID()
        layer.maskRegion = region
        layer.maskOff = false
        layer.maskFeather = nil
        layer.inverted = false
        layer.alias = layer.title+" 选区"
        layer.locked = false
        layer.visible = true
        model.add(layer)
        model.doc.lastAction = "通过拷贝的图层"
        model.selection = nil
        model.tool = .move
    }

    var cropLayout: CropBounds { CropBounds(canvas:model.doc.frame,aspect:cropAspect) }

    var cropBounds: CGRect {
        if let box = pendingCrop, model.doc.frame.contains(box) { return box }
        return cropLayout.initial
    }

    func commitCrop() {
        let bounds = cropBounds
        model.crop(to:bounds)
        guard model.notice == nil else { return }
        pendingCrop = nil
        if model.doc.active.hasPhoto { changeTab(.adjust) }
        else { choose(.move) }
    }

    var aspectMenu: some View {
        let labels = ["自由","1:1","4:5","3:2","16:9","9:16"]
        let values: [CGFloat] = [0,1,4/5,3/2,16/9,9/16]
        return Menu {
            ForEach(labels.indices,id:\.self) { i in
                Button(labels[i]) {
                    cropAspect = values[i]
                    pendingCrop = nil
                }
            }
        } label: {
            Label(labels[values.firstIndex(of:cropAspect) ?? 0],systemImage:"aspectratio")
        }
    }

    func drawRect(_ a:CGPoint,_ b:CGPoint)->CGRect {
        let x = b.x-a.x, y = b.y-a.y
        return CGRect(x:min(a.x,a.x+x),y:min(a.y,a.y+y),width:abs(x),height:abs(y))
    }
}

struct CropGrid: View {
    var rect: CGRect
    var scale: CGFloat
    var body: some View {
        Canvas { ctx,size in
            let box = rect.applying(CGAffineTransform(scaleX:scale,y:scale))
            var shade = Path(CGRect(origin:.zero,size:size))
            shade.addRect(box)
            ctx.fill(shade,with:.color(.black.opacity(0.6)),style:FillStyle(eoFill:true))
            var path = Path(box)
            for t in [CGFloat(1)/3,CGFloat(2)/3] {
                let x = box.minX+box.width*t, y = box.minY+box.height*t
                path.move(to:CGPoint(x:x,y:box.minY))
                path.addLine(to:CGPoint(x:x,y:box.maxY))
                path.move(to:CGPoint(x:box.minX,y:y))
                path.addLine(to:CGPoint(x:box.maxX,y:y))
            }
            ctx.stroke(path,with:.color(.white.opacity(0.55)),lineWidth:0.75)
            ctx.stroke(Path(box),with:.color(.white),lineWidth:1.5)
            var grips = Path()
            let length = min(19,box.width/5,box.height/5)
            for x in [box.minX,box.maxX] {
                for y in [box.minY,box.maxY] {
                    grips.move(to:CGPoint(x:x+(x == box.minX ? length : -length),y:y))
                    grips.addLine(to:CGPoint(x:x,y:y))
                    grips.addLine(to:CGPoint(x:x,y:y+(y == box.minY ? length : -length)))
                }
                grips.move(to:CGPoint(x:x,y:box.midY-length/2))
                grips.addLine(to:CGPoint(x:x,y:box.midY+length/2))
            }
            for y in [box.minY,box.maxY] {
                grips.move(to:CGPoint(x:box.midX-length/2,y:y))
                grips.addLine(to:CGPoint(x:box.midX+length/2,y:y))
            }
            ctx.stroke(grips,with:.color(.white),style:StrokeStyle(lineWidth:4,lineCap:.square))
        }
    }
}

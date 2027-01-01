import SwiftUI
import Foundation

@main
struct ColorChecks {
    static func main() {
        var passed = 0
        var failed: [String] = []
        func check(_ label:String,_ ok:Bool) {
            if ok { passed += 1 } else { failed.append(label) }
        }
        func rgba(_ pixels:[UInt8],_ change:(UnsafeMutablePointer<UInt8>)->Void) -> [UInt8] {
            var output = pixels
            output.withUnsafeMutableBufferPointer { p in change(p.baseAddress!) }
            return output
        }
        let identity = Grade().table
        check("identity",identity == (0..<768).map { UInt8($0%256) })
        var grade = Grade()
        grade.exposure = 1
        check("exposure",grade.map(48,0) == 96 && grade.map(180,2) == 255)
        var curve = Transfer()
        curve.knots[2].y = 0.6
        let values = (0...255).map { curve.map(CGFloat($0)/255) }
        check("monotone",(1...255).allSatisfy { values[$0] >= values[$0-1] })
        check("knots",curve.knots.allSatisfy { abs(curve.map($0.x)-$0.y) < 0.0001 })
        curve.knots[1].x = 0
        check("invalid knots",!curve.valid)
        var mixer = Mixer()
        mixer.bands[0].saturation = -1
        check("wrap",mixer.interpolate(360) == mixer.interpolate(0))
        let colors:[UInt8] = [255,0,0,255, 0,0,125,125, 0,0,0,0]
        let tinted = rgba(colors) { Developer(mixer).process($0,3,1) }
        check("HSL",tinted[0] == tinted[1] && tinted[1] == tinted[2])
        check("premult",Array(tinted.suffix(8)) == Array(colors.suffix(8)))
        let gray:[UInt8] = [40,40,40,255, 40,40,40,255, 40,40,40,255]
        var c = Correction(kind:.radial)
        c.exposure = 1
        let spot = rgba(gray) { c.apply($0,width:3,height:1) }
        check("radial",spot[0] == 40 && spot[4] == 80 && spot[8] == 40)
        c.invert = true
        let inv = rgba(gray) { c.apply($0,width:3,height:1) }
        check("invert",inv[0] == 80 && inv[4] == 40 && inv[8] == 80)
        c.kind = .range
        c.invert = false
        c.center = 40.0/255
        check("luma",rgba(gray) { c.apply($0,width:3,height:1) }[4] == 80)
        c.kind = .brush
        c.dabs = [Dab(point:.zero,radius:0.2,subtract:false)]
        check("dab",rgba(gray) { c.apply($0,width:3,height:1) }[0] == 80)
        c.dabs.append(Dab(point:.zero,radius:0.2,subtract:true))
        check("subtract",rgba(gray) { c.apply($0,width:3,height:1) } == gray)
        var layer = Project.summit().active
        layer.angle = 37
        layer.flip = true
        let p = CGPoint(x:0.6,y:0.16)
        let q = layer.normalized(layer.onCanvas(p))
        check("transform",hypot(p.x-q.x,p.y-q.y)<0.0001)
        layer.repairs = [RepairStroke(source:CGPoint(x:0.5/3,y:0.5),trail:[CGPoint(x:0.5,y:0.5)],
                           radius:0.18,softness:0.4,opacity:1,matchTone:false)]
        let stamp = rgba(colors) { layer.applyRepairs($0,3,1) }
        check("clone",stamp == [255,0,0,255, 125,0,0,125, 0,0,0,0])
        var editor = Editor()
        editor.checkpoint("sample")
        editor.doc.active = layer
        editor.undo()
        check("undo",editor.doc.active.repairs.isEmpty)
        editor.undo(true)
        check("redo",editor.doc.active.repairs == layer.repairs)
        var detail = DetailSettings()
        detail.sharpen = 0.8
        let edge:[UInt8] = [80,80,80,255, 128,128,128,255, 80,80,80,255]
        let sharper = rgba(edge) { detail.process($0,3,1) }
        check("sharp",sharper[4]>128 && sharper[7]==255)
        detail.sharpen = 0
        detail.noise = 1
        check("luma noise",rgba(edge) { detail.process($0,3,1) }[4]<128)
        detail.noise = 0
        detail.chroma = 0.85
        let speck:[UInt8] = [80,80,80,255, 120,71,50,255, 80,80,80,255]
        check("chroma",rgba(speck) { detail.process($0,3,1) }[4]<120)
        detail.clarity = 0.4
        detail.texture = -0.4
        check("uniform",rgba(gray) { detail.process($0,3,1) } == gray)
        detail.dehaze = 0.5
        check("haze",rgba(gray) { detail.process($0,3,1) }[4]<40)
        var lens = Optics()
        let plane = Array(repeating:edge,count:3).flatMap { $0 }
        check("optical identity",rgba(plane) { lens.process($0,3,3) } == plane)
        lens.angle = 0.5
        lens.horizontal = 0.25
        let corrected = rgba(plane) { lens.process($0,3,3) }
        check("constrain",stride(from:3,to:36,by:4).allSatisfy { corrected[$0]==255 } && corrected != plane)
        lens.constrain = false
        check("free geometry",rgba(plane) { lens.process($0,3,3) }.contains(0))
        var hist = [Int](repeating:0,count:256)
        hist[50] = 100
        var tone = Grade()
        tone.autoLight(hist)
        check("auto bright",tone.exposure>0 && tone.valid)
        hist[50]=0; hist[241]=100
        tone.autoLight(hist)
        check("auto dark",tone.exposure<0 && tone.valid)
        var key = Correction(kind:.color)
        key.exposure = -1
        key.pickedRGB = 0xff0000
        let isolated = rgba(colors) { key.apply($0,width:3,height:1) }
        check("colour range",isolated[0]==128 && isolated[6]==125 && isolated[7]==125)
        key.invert = true
        let inverse = rgba(colors) { key.apply($0,width:3,height:1) }
        check("colour inverse",inverse[0]==255 && inverse[6]<125)
        layer.grade.detail = detail
        layer.masks = [key]
        layer.saveVersion("A")
        layer.masks = []
        layer.grade = Grade()
        layer.restoreVersion(layer.snapshots[0])
        check("version",layer.grade.detail==detail && layer.masks==[key])
        for i in 0...10 { layer.saveVersion(String(i)) }
        check("version bounds",layer.snapshots.count==10 && layer.snapshots[0].name=="1")
        if let blob = try? JSONEncoder().encode(layer), let saved = try? JSONDecoder().decode(Layer.self,from:blob) {
            check("round trip",saved.grade==layer.grade && saved.snapshots.count==10 && saved.snapshots.allSatisfy(\.valid))
        } else { check("round trip",false) }
        var base = ColorRendering()
        base.primaries[0].shift = 0.8
        check("neutral axis",rgba(gray) { base.process($0,3) } == gray)
        check("primary shift",rgba(colors) { base.process($0,3) }[1]>0)
        base.profile = .mono
        let mono = rgba(colors) { base.process($0,3) }
        check("profile",mono[0]==mono[1] && mono[1]==mono[2] && mono[7]==125)
        var blur = FocusBlur()
        blur.amount = 1
        blur.size = 0.05
        blur.feather = 0.1
        let blurred = rgba(plane) { blur.process($0,3,3) }
        check("radial blur",blurred[16]==plane[16] && blurred[0]>plane[0] && blurred[3]==255)
        blur.linear = true
        let lineBlur = rgba(plane) { blur.process($0,3,3) }
        check("tilt shift",lineBlur[12]==plane[12] && lineBlur[0] != plane[0])
        check("uniform blur",rgba(gray) { blur.process($0,3,1) } == gray)
        var autoWhite = Grade()
        hist[241] = 2; hist[73] = 97; hist[25] = 1
        autoWhite.autoLight(hist)
        check("highlight headroom",autoWhite.map(240,0)<255)
        check("median lift",autoWhite.map(73,0)>73)
        check("EV precision",PhotoDial.exposure.input("+0.37") == 0.37)
        check("localized number",PhotoDial.straighten.input("−7,5") == -0.5)
        check("limit recovery",PhotoDial.noise.input("-50") == 0 && PhotoDial.exposure.input("12") == 4)
        check("reject invalid numbers",PhotoDial.shadows.input("nan")==nil && PhotoDial.contrast.input("inf")==nil)
        check("unique controls",Set(PhotoDial.allCases.map(\.key)).count == PhotoDial.allCases.count)
        for dial in PhotoDial.allCases {
            var copy = Grade()
            let roundTrips = dial.ticks.allSatisfy { n in
                let v = Double(n)/dial.steps
                copy[keyPath:dial.key] = v
                guard let result = dial.input(dial.number(v)) else { return false }
                return copy.valid && abs(v-result)<0.00001 && copy[keyPath:dial.key]==v
            }
            check(dial.rawValue+" round trip",roundTrips)
        }
        var source = Project.summit().active
        for look in Look.builtins.dropFirst() {
            let recipe = LookAdjustment(layerID:source.id,source:Grade(),look:look)
            check(look.name+" full strength",recipe.result == look.grade)
        }
        source.grade.exposure = 0.45
        source.grade.curves[1].knots[1].y = 0.19
        source.grade.lens.vertical = 0.25
        source.grade.detail.texture = 0.31
        source.grade.warmth = -0.4
        var mixLook = LookAdjustment(layerID:source.id,source:source.grade,look:Look.builtins[1])
        mixLook.amount = 0
        check("look zero restores source",mixLook.result == source.grade)
        mixLook.amount = 0.5
        let half = mixLook.result
        check("look midpoint",abs(half.warmth + 0.105) < 1e-6 && half.mix.fade == 0.125)
        check("look preserves adjustments",half.exposure == source.grade.exposure && half.curves == source.grade.curves &&
              half.lens == source.grade.lens && half.detail == source.grade.detail)
        var changed = source
        changed.grade = half
        check("look tracks current grade",mixLook.matches(changed) && !mixLook.matches(source))
        changed.id = UUID()
        check("look is layer specific",!mixLook.matches(changed))
        check("valid look strengths",Look.builtins.dropFirst().allSatisfy { look in
            (0...100).allSatisfy { step in
                LookAdjustment(layerID:source.id,source:source.grade,look:look,amount:Double(step)/100).result.valid
            }
        })
        let page = CGRect(x:0,y:0,width:900,height:600)
        let square = CropBounds(canvas:page,aspect:1)
        let startBox = square.initial
        check("centered crop",startBox == CGRect(x:150,y:0,width:600,height:600))
        let corner = square.dragging(startBox,from:CGPoint(x:150,y:0),to:CGPoint(x:250,y:160),reach:22)
        check("opposite corner fixed",corner == CGRect(x:310,y:160,width:440,height:440))
        let slide = square.dragging(corner,from:CGPoint(x:500,y:350),to:CGPoint(x:-1200,y:1200),reach:22)
        check("crop clamped",slide == CGRect(x:0,y:160,width:440,height:440))
        let side = square.dragging(startBox,from:CGPoint(x:750,y:300),to:CGPoint(x:550,y:350),reach:22)
        check("side retains aspect",side == CGRect(x:150,y:100,width:400,height:400))
        let free = CropBounds(canvas:page,aspect:0)
        let thin = free.dragging(page,from:.zero,to:CGPoint(x:1600,y:1700),reach:22)
        check("positive size",thin == CGRect(x:892,y:592,width:8,height:8))
        var cropEditor = Editor()
        let oldPage = cropEditor.doc.frame
        cropEditor.crop(to:oldPage)
        check("unchanged crop",cropEditor.past.isEmpty)
        cropEditor.crop(to:corner)
        check("crop moves layers",cropEditor.doc.active.bounds.origin == CGPoint(x:-310,y:-160) &&
              cropEditor.doc.size == corner.size && cropEditor.past.count == 1)
        cropEditor.undo()
        check("undo crop",cropEditor.doc.frame == oldPage && cropEditor.doc.active.bounds == oldPage)
        print("Passed \(passed) | Failed \(failed.count)  "+failed.joined(separator:", "))
        if !failed.isEmpty { exit(1) }
    }
}

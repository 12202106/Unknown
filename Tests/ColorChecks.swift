import SwiftUI
import Foundation

// Standalone SwiftUI test harness. Run with the model sources listed in README.
// The browser preview and the editor use the same per-pixel algorithms.
@main
struct ColorChecks: App {
    var body:some Scene {
        WindowGroup { Text(checkResults()).padding() }
    }

    func checkResults() -> String {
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
        return "Passed \(passed) | Failed \(failed.count)  "+failed.joined(separator:", ")
    }
}

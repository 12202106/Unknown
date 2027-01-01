import SwiftUI
import Foundation
#if os(iOS)
import UIKit
#endif

struct Artboard: View {
    let project: Project
    let scale: CGFloat
    var draft: Stroke? = nil
    var translation: CGSize = .zero
    var fast = false
    var warnings = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(project.layers) { layer in
                if layer.visible {
                    let current = layer.id == project.active.id
                    Plane(layer: layer, scale: scale, draft: current ? draft : nil,fast:current && fast,warnings:current && warnings)
                        .frame(width: project.size.width*scale, height: project.size.height*scale)
                        .compositingGroup()
                        .opacity(layer.opacity)
                        .blendMode(layer.blend.mode)
                        .offset(current ? translation : .zero)
                }
            }
        }
        .frame(width: project.size.width*scale, height: project.size.height*scale)
        .clipped()
        .compositingGroup()
        .allowsHitTesting(false)
    }
}

struct Plane: View {
    var layer: Layer
    var scale: CGFloat
    var draft: Stroke? = nil

    var fast = false
    var warnings = false

    @ViewBuilder var base: some View {
        switch layer.kind {
        case .fill: rgb(layer.color)
        case .gradient:
            LinearGradient(colors:[rgb(layer.color),rgb(layer.second)],startPoint:.topLeading,endPoint:.bottomTrailing)
        case .shape:
            if layer.oval { Ellipse().fill(rgb(layer.color)) }
            else { Rectangle().fill(rgb(layer.color)) }
        case .alpine, .summit, .photo:
            if let raster = PhotoCache.shared.render(layer, scale:scale,fast:fast,warnings:warnings) {
                raster.image
            } else {
                #if !os(iOS)
                if layer.kind == .alpine { MountainPrint(grade:layer.grade) }
                #endif
            }
        case .text:
            Text(layer.name)
                .font(.system(size: layer.fontSize * scale, weight: .bold, design: .default))
                .tracking(layer.tracking * scale)
                .foregroundStyle(rgb(layer.color)).lineLimit(1).minimumScaleFactor(0.1)
        case .birds:
            Path { path in
                let unit = layer.bounds.width*scale/180
                let birds: [[CGFloat]] = [[26,51,20],[74,31,24],[110,60,14],[155,20,16],[83,81,10]]
                for bird in birds {
                    let x = bird[0]*unit, y = bird[1]*unit, r = bird[2]*unit
                    path.move(to: CGPoint(x:x-r,y:y-r*0.28))
                    path.addQuadCurve(to: CGPoint(x:x,y:y), control: CGPoint(x:x-r*0.5,y:y-r*0.31))
                    path.addQuadCurve(to: CGPoint(x:x+r,y:y-r*0.45), control: CGPoint(x:x+r*0.3,y:y-r*0.41))
                    path.addQuadCurve(to: CGPoint(x:x,y:y+r*0.2), control: CGPoint(x:x+r*0.34,y:y-r*0.22))
                    path.closeSubpath()
                }
            }.fill(rgb(0x2b1943))
        case .ink: Color.clear
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            base.frame(width: layer.bounds.width*scale, height: layer.bounds.height*scale)
                .scaleEffect(x:layer.flip ? -1 : 1,y:1)
                .rotationEffect(.degrees(layer.angle))
                .offset(x: layer.bounds.minX*scale, y: layer.bounds.minY*scale)
            ForEach(layer.strokes.indices, id: \.self) { i in
                Trace(stroke: layer.strokes[i], scale: scale)
            }
            if let draft { Trace(stroke: draft, scale: scale) }
        }
        .compositingGroup()
        .mask(alignment:.topLeading) {
            if let region = layer.maskRegion, !layer.maskOff {
                RegionMask(region:region,scale:scale,inverted:layer.inverted)
                    .blur(radius:(layer.maskFeather ?? 0)*scale)
            } else { Rectangle() }
        }
        .brightness(layer.tone.brightness)
        #if os(iOS)
        .contrast(layer.tone.contrast)
        .saturation(layer.tone.saturation)
        .hueRotation(.degrees(layer.tone.hue))
        #endif
        .shadow(color:.black.opacity(layer.tone.shadow>0 ? 0.65 : 0),
                radius:layer.tone.shadow*scale,x:0,y:layer.tone.shadow*scale)
    }
}

struct Trace: View {
    let stroke: Stroke
    let scale: CGFloat
    var body: some View {
        Path { path in
            if let p = stroke.points.first {
                path.move(to: CGPoint(x: p.x*scale,y: p.y*scale))
                if stroke.points.count == 1 {
                    path.addLine(to: CGPoint(x:p.x*scale+0.01,y:p.y*scale))
                }
                for point in stroke.points.dropFirst() {
                    path.addLine(to: CGPoint(x:point.x*scale,y:point.y*scale))
                }
            }
        }
        .stroke(rgb(stroke.color), style: StrokeStyle(lineWidth: stroke.width*scale, lineCap: .round, lineJoin: .round))
        .opacity(stroke.opacity)
        .mask(alignment: .topLeading) {
            if let clip = stroke.clip {
                RegionMask(region:clip,scale:scale,inverted:false)
            } else { Rectangle() }
        }
        .blendMode(stroke.erased ? .destinationOut : .normal)
    }
}

#if !os(iOS)
// The Linux SwiftUI viewer does not load Xcode asset catalogs.
// A scalable landscape supplies the sample photo layer in that environment.
struct MountainPrint: View {
    var grade: Grade
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x*w, y: y*h) }
            func polygon(_ pairs: [CGFloat]) -> Path {
                var p = Path()
                p.move(to: point(pairs[0],pairs[1]))
                for i in stride(from: 2, to: pairs.count, by: 2) {
                    p.addLine(to: point(pairs[i],pairs[i+1]))
                }
                p.closeSubpath()
                return p
            }
            let sky = Gradient(colors: [grade.color(0x221354), grade.color(0x6c2579), grade.color(0xef5163), grade.color(0xff992a)])
            ctx.fill(Path(CGRect(origin: .zero, size:size)), with: .linearGradient(sky, startPoint: .zero, endPoint: point(0,0.6)))
            let sun = CGRect(x: w*0.44,y: h*0.57-w*0.06,width: w*0.12,height: w*0.12)
            ctx.fill(Path(ellipseIn: sun),with: .color(grade.color(0xffeb9a)))
            let ranges: [[CGFloat]] = [
                [0,0.54, 0.17,0.48, 0.23,0.53, 0.3,0.58, 0.36,0.57, 0.39,0.55, 0.47,0.59, 0.52,0.61, 0.57,0.58, 0.69,0.54, 0.71,0.5, 1,0.44],
                [0,0.45, 0.06,0.42, 0.12,0.39, 0.15,0.4, 0.17,0.48, 0.21,0.46, 0.24,0.51, 0.26,0.5, 0.32,0.58, 0.4,0.6, 0.52,0.64, 0.58,0.61, 0.65,0.6, 0.74,0.51, 0.78,0.53, 0.82,0.45, 0.92,0.405, 1,0.44],
                [0,0.49, 0.08,0.53, 0.19,0.56, 0.28,0.61, 0.31,0.6, 0.43,0.64, 0.54,0.665, 0.62,0.622, 0.73,0.6, 0.8,0.56, 0.85,0.55, 1,0.48],
                [0,0.565, 0.2,0.625, 0.26,0.62, 0.35,0.67, 0.45,0.69, 0.57,0.695, 0.69,0.645, 0.8,0.64, 1,0.55]
            ]
            for i in ranges.indices {
                let colors: [UInt32] = [0xc9606a,0x573567,0x2d3865,0x142d51]
                ctx.fill(polygon(ranges[i]+[1,1,0,1]),with:.color(grade.color(colors[i])))
                if i == 1 {
                    let faces: [[CGFloat]] = [
                        [0.12,0.39,0.15,0.4,0.17,0.48,0.21,0.46,0.24,0.51,0.26,0.5,0.32,0.58,0.39,0.6,0.27,0.58,0.25,0.55,0.24,0.58,0.18,0.52,0.14,0.51,0.13,0.44,0.09,0.49],
                        [0.92,0.405,0.82,0.45,0.78,0.53,0.74,0.51,0.65,0.6,0.58,0.61,0.73,0.59,0.75,0.55,0.8,0.54,0.85,0.49,0.87,0.51]
                    ]
                    for face in faces { ctx.fill(polygon(face),with:.color(grade.color(0xff8964))) }
                }
            }
            let lake = Gradient(colors:[grade.color(0xff9372),grade.color(0x187c96),grade.color(0x0b536d),grade.color(0x122443)])
            ctx.fill(polygon([0,0.69,1,0.69,1,1,0,1]),with:.linearGradient(lake,startPoint:point(0,0.69),endPoint:point(0,1)))
            for i in 0..<62 {
                let y = 0.69+CGFloat(i)*0.004
                let x = CGFloat(i*47%11)*0.005+0.45
                let length = 0.015+CGFloat(i*31%17)*0.005
                ctx.fill(polygon([x,y,x+length,y,x+0.03,y+0.003]),with:.color(grade.color(0xffbb71)))
            }
            var trees = Path()
            for i in 0..<68 {
                let u = CGFloat(i%34)/105
                let x: CGFloat = i<34 ? u : 1-u
                let y = 0.75-u*0.18
                let length = (0.35-u)*CGFloat(i*31%19+4)*0.036
                for j in 0..<6 {
                    let v = y-length+CGFloat(j)*length*0.14
                    let r = length*CGFloat(j+3)*0.024
                    trees.addPath(polygon([x,v,x-r,v+length*0.31,x+r,v+length*0.31]))
                }
            }
            ctx.fill(trees,with:.color(grade.color(0x081930)))
            ctx.fill(polygon([0,0.68,0.35,0.69,0,0.77,0,1,1,1,1,0.68,0.65,0.69,1,0.77,1,0.94,0.75,1,0.28,1,0,0.94]),with:.color(grade.color(0x081930)))
            ctx.fill(polygon([0.64,0.8,0.68,0.803,0.72,0.8,0.71,0.811,0.65,0.811]),with:.color(grade.color(0xf23637)))
        }
    }
}
#endif


struct RegionMask: View {
    var region: Region
    var scale: CGFloat
    var inverted: Bool
    var body: some View {
        GeometryReader { geo in
            Path { p in
                if inverted { p.addRect(CGRect(origin:.zero,size:geo.size)) }
                p.addPath(region.path(scale))
            }.fill(Color.white,style:FillStyle(eoFill:true))
        }
    }
}

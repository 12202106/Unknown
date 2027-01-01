import SwiftUI
import Foundation
import UIKit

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
        .contrast(layer.tone.contrast)
        .saturation(layer.tone.saturation)
        .hueRotation(.degrees(layer.tone.hue))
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

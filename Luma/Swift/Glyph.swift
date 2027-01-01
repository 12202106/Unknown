import SwiftUI

struct Glyph: View {
    var name: String
    var body: some View {
        #if os(iOS)
        Image(systemName: name)
        #else
        if paths.isEmpty {
            Image(systemName:name)
        } else {
            Path { p in
                for part in paths {
                    p.move(to: CGPoint(x:part[0],y:part[1]))
                    for i in stride(from:2,to:part.count,by:2) {
                        p.addLine(to:CGPoint(x:part[i],y:part[i+1]))
                    }
                }
            }.stroke(style:StrokeStyle(lineWidth:1.75,lineCap:.round,lineJoin:.round))
                .frame(width:20,height:20)
        }
        #endif
    }

    #if !os(iOS)
    func ring(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) -> [CGFloat] {
        var a = [CGFloat]()
        for n in 0...18 {
            let t = CGFloat(n) * CGFloat.pi/9
            a += [x+cos(t)*r,y+sin(t)*r]
        }
        return a
    }
    var paths: [[CGFloat]] {
        switch name {
        case "chart.bar.xaxis": return [[1,18,19,18],[3,14,3,10,5,10,5,14],[9,14,9,3,11,3,11,14],[15,14,15,7,17,7,17,14]]
        case "square.grid.2x2": return [[2,2,8,2,8,8,2,8,2,2],[12,2,18,2,18,8,12,8,12,2],[2,12,8,12,8,18,2,18,2,12],[12,12,18,12,18,18,12,18,12,12]]
        case "perspective": return [[4,2,16,2,19,18,1,18,4,2],[10,2,10,18],[3,9,17,9]]
        case "swatchpalette": return [[2,18,2,2,7,2,7,18,2,18],[7,9,13,3,17,7,7,17],[14,12,19,12,19,18,7,18]]
        case "slider.horizontal.3": return [[1,3,5,3],[9,3,19,3],[1,10,12,10],[16,10,19,10],[1,17,3,17],[7,17,19,17],ring(7,3,2),ring(14,10,2),ring(5,17,2)]
        case "triangle": return [[10,1,19,18,1,18,10,1],[10,2,10,17],[6,10,6,17]]
        case "clock.arrow.circlepath": return [ring(10,10,8),[10,5,10,10,14,12],[2,2,2,7,7,7]]
        case "chevron.up": return [[3,13,10,6,17,13]]
        case "chevron.down": return [[3,7,10,14,17,7]]
        case "sun.max":
            return [ring(10,10,4.7),[10,0,10,2],[10,18,10,20],[0,10,2,10],[18,10,20,10],[3,3,4.3,4.3],[15.7,15.7,17,17],[3,17,4.3,15.7],[15.7,4.3,17,3]]
        case "chart.xyaxis.line":
            return [[1,1,1,19,19,19],[2,16,6,15,8,13,11,6,14,3,19,2]]
        case "camera.aperture":
            return [ring(10,10,9),[6,2,12,2,17,12],[18,6,12,16,5,16],[14,18,7,8,11,2],[2,14,7,8],[2,6,7,16],[7,12,17,12]]
        case "rectangle.split.2x1":
            return [[10,0,10,20],[6,3,1,3,1,17,6,17],[14,3,19,3,19,17,14,17]]
        case "bandage": return [[2,12,12,2,16,2,18,4,18,8,8,18,4,18,2,16,2,12],[6,8,12,14],[8,6,14,12]]
        case "drop":
            return [[10,0.8,4,9,3.5,13,5,17,8,19,12,19,15,17,16.5,13,16,9,10,0.8],[7,12,8,15,10,16]]
        case "slider.vertical.3":
            return [[3,1,3,7],[3,11,3,19],[10,1,10,12],[10,16,10,19],[17,1,17,4],[17,8,17,19],ring(3,9,2),ring(10,14,2),ring(17,6,2)]
        case "circle.hexagongrid":
            return [ring(10,10,9),ring(10,10,3),[10,1,10,7],[12,12,17,16],[8,12,3,16]]
        case "circle.dashed":
            return [[6,2,9,1],[13,1.5,16,3],[18,6,19,9],[18.5,13,17,16],[14,18,11,19],[7,18.5,4,17],[2,14,1,11],[1.5,7,3,4]]
        case "camera.filters": return [ring(10,6,5),ring(6,13,5),ring(14,13,5)]
        case "square.stack.3d.up.fill","square.3.layers.3d":
            return [[1,6,10,1.5,19,6,10,10.5,1,6],[1,10,10,14.5,19,10],[1,14,10,18.5,19,14]]
        case "arrow.up.and.down.and.arrow.left.and.right":
            return [[1,10,19,10],[10,1,10,19],[7,4,10,1,13,4],[7,16,10,19,13,16],[4,7,1,10,4,13],[16,7,19,10,16,13]]
        case "rectangle.dashed":
            return [[2,6,2,3,5,3],[9,3,11,3],[15,3,18,3,18,6],[18,10,18,11],[2,10,2,11],[2,14,2,17,5,17],[9,17,11,17],[15,17,18,17,18,14]]
        case "paintbrush.pointed.fill":
            return [[6,11,15,1.5,18,1,18.5,4,9,14,6,11],[6,11,3,12,1,19,7,18,9,14],[9,9,12,12]]
        case "eraser.fill":
            return [[6,18,1,13,12,2,14,2,19,7,8,18,6,18],[6,8,13,14],[8,18,18,18]]
        case "hand.raised":
            return [[6,10,6,3,8,3,8,9,9,1,11,1,11,9,12,2,14,2,14,9,15,5,17,5,17,14,15,18,8,18,2,10,3,8,6,11]]
        case "viewfinder","scope":
            return [[2,7,2,2,7,2],[13,2,18,2,18,7],[18,13,18,18,13,18],[7,18,2,18,2,13],[9,10,11,10]]
        case "square.on.square":
            return [[2,13,2,2,13,2],[7,7,18,7,18,18,7,18,7,7]]
        case "terminal": return [[2,4,8,10,2,16],[10,16,18,16]]
        case "lasso": return [[6,14,1,10,2,5,9,2,16,3,19,7,17,12,9,14,6,14,4,17,7,18,8,15,11,19]]
        case "rectangle.lefthalf.inset.filled": return [[2,3,18,3,18,17,2,17,2,3],[5,4,5,16],[8,4,8,16],[12,4,12,16]]
        case "rectangle.inset.filled":return [[1,3,19,3,19,17,1,17,1,3],[8,6,12,6,14,8,14,12,12,14,8,14,6,12,6,8,8,6]]
        case "square.on.circle":return [[1,8,12,8,12,19,1,19,1,8],[6,7,8,3,12,1,16,3,19,7,17,12,13,14]]
        case "mountain.2": return [[1,17,8,4,12,11,15,7,20,17,1,17]]
        default: return []
        }
    }
    #endif
}

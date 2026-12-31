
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
    var paths: [[CGFloat]] {
        switch name {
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


import Foundation

// Crop geometry lives in document coordinates. The fixed edge never moves,
// even when the drag overshoots the document or crosses the opposite grip.
struct CropBounds {
    let canvas: CGRect
    let aspect: CGFloat

    var initial: CGRect {
        guard aspect > 0 else { return canvas }
        let width = min(canvas.width, canvas.height * aspect)
        let height = width/aspect
        return CGRect(x:canvas.midX-width/2,y:canvas.midY-height/2,width:width,height:height)
    }

    func dragging(_ box: CGRect, from start: CGPoint, to point: CGPoint, reach: CGFloat) -> CGRect {
        guard canvas.contains(box), box.width >= 8, box.height >= 8 else { return initial }
        let dx = point.x - start.x, dy = point.y - start.y
        let hitX = min(reach,box.width/3), hitY = min(reach,box.height/3)
        guard box.insetBy(dx:-hitX,dy:-hitY).contains(start) else { return box }
        let left = abs(start.x-box.minX) <= hitX
        let right = abs(start.x-box.maxX) <= hitX
        let top = abs(start.y-box.minY) <= hitY
        let bottom = abs(start.y-box.maxY) <= hitY
        let dragX = left || right, dragY = top || bottom
        if !dragX && !dragY {
            let x = min(canvas.maxX-box.width,max(canvas.minX,box.minX+dx))
            let y = min(canvas.maxY-box.height,max(canvas.minY,box.minY+dy))
            return CGRect(origin:CGPoint(x:x,y:y),size:box.size)
        }

        let limitX = left ? box.maxX-canvas.minX : canvas.maxX-box.minX
        let limitY = top ? box.maxY-canvas.minY : canvas.maxY-box.minY
        var width = dragX ? min(limitX,max(8,box.width + (left ? -dx : dx))) : box.width
        var height = dragY ? min(limitY,max(8,box.height + (top ? -dy : dy))) : box.height
        if aspect > 0 {
            let maxW = dragX ? limitX : 2*min(box.midX-canvas.minX,canvas.maxX-box.midX)
            let maxH = dragY ? limitY : 2*min(box.midY-canvas.minY,canvas.maxY-box.midY)
            let useWidth = dragX && (!dragY || abs(dx) >= abs(dy)*aspect)
            let wanted = useWidth ? width : height*aspect
            width = min(maxW,maxH*aspect,max(8,8*aspect,wanted))
            height = width/aspect
        }
        let x = left ? box.maxX-width : (right ? box.minX : box.midX-width/2)
        let y = top ? box.maxY-height : (bottom ? box.minY : box.midY-height/2)
        return CGRect(x:x,y:y,width:width,height:height).intersection(canvas)
    }
}

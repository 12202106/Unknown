
#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

private struct LumaCommandsKey: FocusedValueKey {
    typealias Value = (WorkspaceAction) -> Void
}

extension FocusedValues {
    var lumaAction: ((WorkspaceAction) -> Void)? {
        get { self[LumaCommandsKey.self] }
        set { self[LumaCommandsKey.self] = newValue }
    }
}

enum WorkspaceAction {
    case new, open, save, png, undo, redo, copyLayer, addLayer, clear, all, fit, panels
    case tool(Tool), panel(Panel)
}

struct WorkbenchCommands: Commands {
    @FocusedValue(\.lumaAction) private var act

    var body: some Commands {
        CommandGroup(replacing:.newItem) {
            Button("新建画布") { act?(.new) }.keyboardShortcut("n")
            Button("打开照片") { act?(.open) }.keyboardShortcut("o")
            Button("保存分层工程") { act?(.save) }.keyboardShortcut("s")
            Button("导出 PNG") { act?(.png) }.keyboardShortcut("e",modifiers:[.command,.shift])
        }
        CommandGroup(after:.undoRedo) {
            Button("撤销画布操作") { act?(.undo) }.keyboardShortcut("z")
            Button("重做画布操作") { act?(.redo) }.keyboardShortcut("z",modifiers:[.command,.shift])
        }
        CommandMenu("图层") {
            Button("新建图层") { act?(.addLayer) }.keyboardShortcut("n",modifiers:[.command,.shift])
            Button("复制图层") { act?(.copyLayer) }.keyboardShortcut("j")
            Button("变换与蒙版") { act?(.panel(.transform)) }.keyboardShortcut("t")
            Button("无损调色") { act?(.panel(.tune)) }
            Button("历史记录") { act?(.panel(.history)) }
        }
        CommandMenu("选择") {
            Button("全部选择") { act?(.all) }.keyboardShortcut("a")
            Button("取消选择") { act?(.clear) }.keyboardShortcut("d")
            Button("矩形选区") { act?(.tool(.select)) }
            Button("套索") { act?(.tool(.lasso)) }
        }
        CommandMenu("工具") {
            ForEach(Tool.allCases,id:\.self) { item in
                Button(item.rawValue) { act?(.tool(item)) }
            }
            Divider()
            Button("离线命令") { act?(.panel(.terminal)) }.keyboardShortcut("k")
            Button("适合屏幕") { act?(.fit) }.keyboardShortcut("0")
            Button("切换工作区面板") { act?(.panels) }.keyboardShortcut("1")
        }
    }
}

extension Studio {
    func dispatch(_ action: WorkspaceAction) {
        guard !busy && panel == nil else { return }
        switch action {
        case .new: panel = .size
        case .open: importingLayer = false; showPhotos = true
        case .save: export(.json)
        case .png: export(.png)
        case .undo: model.undo()
        case .redo: model.undo(true)
        case .addLayer: model.add(Layer(name:"图层 \(model.doc.layers.count+1)",kind:.ink,bounds:model.doc.frame))
        case .copyLayer: model.duplicate()
        case .clear: model.selection = nil
        case .all: model.selection = Region(bounds:model.doc.frame)
        case .fit: model.fit()
        case .panels: hidePanels.toggle()
        case .panel(let value): panel = value
        case .tool(let value): choose(value)
        }
    }
}
#endif


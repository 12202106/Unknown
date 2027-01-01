#if targetEnvironment(simulator)
import SwiftUI
import UIKit

enum TabTrace {
    private static let tracing = ProcessInfo.processInfo.arguments.contains("switch-tabs")

    static func event(_ message: String) {
        if tracing { FileHandle.standardError.write(Data(("TabTrace " + message + "\n").utf8)) }
    }
}

extension Studio {
    // Reproducible launch configurations for the simulator screenshot job.
    func configureSimulatorScene() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-LumaScene"), i+1 < args.count else { return }
        let name = args[i+1]
        if name.hasPrefix("landscape") {
            try? await Task.sleep(for:.milliseconds(600))
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            scene?.requestGeometryUpdate(.iOS(interfaceOrientations:.landscapeRight))
        }
        switch name {
        case "switch-tabs":
            // Exercise the real selection handler in a single window, including
            // returning to the initial tab. Keep listening between settled frames.
            do {
                try await Task.sleep(for:.seconds(5))
                TabTrace.event("start")
                for tab in [WorkspaceTab.filters,.crop,.tools,.adjust] {
                    changeTab(tab)
                    try await Task.sleep(for:.milliseconds(1500))
                    TabTrace.event("selected \(currentTab.rawValue)")
                }
                TabTrace.event("end")
            } catch { return }
        case "filters": changeTab(.filters)
        case "film":
            changeTab(.filters)
            applyLook(Look.builtins[1])
        case "layers": panel = .layers
        case "crop": changeTab(.crop)
        case "tools": changeTab(.tools)
        case "curve", "landscape-curve": selectModule(.curve)
        case "landscape-color": selectModule(.wheels)
        default: break
        }
    }
}
#endif

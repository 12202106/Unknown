#if targetEnvironment(simulator)
import SwiftUI
import UIKit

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
        case "filters": changeTab(.filters)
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

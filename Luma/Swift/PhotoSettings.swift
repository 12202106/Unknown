import Foundation
import SwiftUI

struct RawTuning: Codable, Equatable {
    var whiteBalance = 0
    var highlights = 1
    var exposure = 0.0
    var valid:Bool { (0...2).contains(whiteBalance) && (0...2).contains(highlights) && abs(exposure)<=2 }
}

struct RawAsset: Codable {
    let original:Data
    var tuning:RawTuning
    var description:String
}

struct PhotoVersion: Identifiable, Codable {
    var id = UUID()
    var name:String
    var grade:Grade
    var masks:[Correction]
    var repairs:[RepairStroke]
    var valid:Bool {
        grade.valid && name.count<=60 && masks.count<=8 && masks.allSatisfy(\.valid) &&
        repairs.count<=64 && repairs.allSatisfy(\.valid)
    }
}

extension Layer {
    var snapshots:[PhotoVersion] {
        get { versions ?? [] }
        set { versions = newValue }
    }

    mutating func saveVersion(_ label:String) {
        if snapshots.count>=10 { snapshots.removeFirst() }
        let version = PhotoVersion(name:label,grade:grade,masks:masks,repairs:repairs)
        snapshots.append(version)
    }

    mutating func restoreVersion(_ version:PhotoVersion) {
        grade = version.grade
        masks = version.masks
        repairs = version.repairs
    }
}

enum FormatChoice:String,CaseIterable {
    case jpeg = "JPEG", png = "PNG", webp = "WebP"
}

struct OutputSettings:Equatable {
    var format = FormatChoice.jpeg
    var quality = 0.9
    var p3 = false
    var lossless = false
    var edge = 0
    var tag:String {
        let space = p3 && format != .webp ? "Display P3" : "sRGB"
        return format.rawValue+" · "+space+" · "+(edge == 0 ? "原尺寸" : "\(edge) px")
    }
}

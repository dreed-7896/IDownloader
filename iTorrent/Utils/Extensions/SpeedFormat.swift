//
//  SpeedFormat.swift
//  IDownloader
//
//  Created by Daniil Vinogradov on 30/10/2023.
//

import Foundation

extension UInt64 {
    var bitrateToHumanReadable: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = .useAll//.subtracting(.useBytes)
        formatter.countStyle = .memory //.decimal
        formatter.allowsNonnumericFormatting = false
        return formatter.string(fromByteCount: Int64(self)).replacingOccurrences(of: "bytes", with: "B")
    }

    /// A short speed for tight spaces (the Dynamic Island, the downloads ring): "850 KB/s", "1.2 MB/s", "12 MB/s".
    var compactSpeed: String {
        let units = ["B", "KB", "MB", "GB"]
        var value = Double(self)
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let number = value < 10 && unit > 0 ? String(format: "%.1f", value) : String(Int(value.rounded()))
        return "\(number) \(units[unit])/s"
    }

    var timeString: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: TimeInterval(self))!
    }
}

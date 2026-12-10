//
//  DownloadActivity.swift
//  Drift
//
//  What is transferring right now, across file downloads and torrents: how many, how fast and
//  how far along. Shown on the Downloads screen and on the browser dock's Downloads button.
//

import Combine
import Foundation
import LibTorrent

final class DownloadActivity: ObservableObject {
    static let shared = DownloadActivity()

    /// Running or queued downloads.
    @Published private(set) var activeCount = 0
    /// Combined progress of running downloads (0...1), or nil when nothing with a known size is running.
    @Published private(set) var progress: Double?
    /// Combined download speed of everything running (bytes per second).
    @Published private(set) var speed: UInt64 = 0

    private var subscriptions = Set<AnyCancellable>()

    private init() {
        let files = FileDownloadService.shared.updates.map { _ in () }
        let fileList = FileDownloadService.shared.$downloads.map { _ in () }
        let torrents = TorrentService.shared.updateNotifier.map { _ in () }
        Publishers.Merge3(files, fileList, torrents)
            .prepend(())
            .throttle(for: .seconds(1), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] in self?.refresh() }
            .store(in: &subscriptions)
    }

    private func refresh() {
        let files = FileDownloadService.shared.downloads.filter { $0.isActive || $0.state == .queued }
        let torrents = TorrentService.shared.torrents.values.filter { $0.snapshot.friendlyState == .downloading }
        let count = files.count + torrents.count
        var done: Double = 0
        var total: Double = 0
        for file in files where file.totalBytes > 0 {
            done += Double(file.receivedBytes)
            total += Double(file.totalBytes)
        }
        for handle in torrents {
            done += Double(handle.snapshot.totalWantedDone)
            total += Double(handle.snapshot.totalWanted)
        }
        let combined = total > 0 ? min(1, done / total) : nil
        let fileSpeed = files.filter(\.isActive).reduce(UInt64(0)) { $0 + $1.speed }
        let torrentSpeed = torrents.reduce(UInt64(0)) { $0 + UInt64($1.snapshot.downloadRate) }
        if activeCount != count { activeCount = count }
        if progress != combined { progress = combined }
        if speed != fileSpeed + torrentSpeed { speed = fileSpeed + torrentSpeed }
    }

    /// "850 KB/s", "1.2 MB/s", "12 MB/s".
    static func compactSpeed(_ bytesPerSecond: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB"]
        var value = Double(bytesPerSecond)
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let number = value < 10 && unit > 0 ? String(format: "%.1f", value) : String(Int(value.rounded()))
        return "\(number) \(units[unit])/s"
    }
}

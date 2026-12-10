//
//  LiveActivityService.swift
//  IDownloader
//
//  Created by Даниил Виноградов on 06.04.2024.
//
//  One Live Activity for everything that's downloading: how many (or the name, when there is
//  just one), overall progress, the combined speed and the time left. The Dynamic Island shows
//  the progress ring and the speed. It ends when nothing is downloading.
//

#if canImport(ActivityKit)
@preconcurrency import ActivityKit
#endif

import Combine
import Foundation
import MvvmFoundation
import UIKit

actor LiveActivityService {
    /// The combined activity's identifier (the attributes' `hash`).
    static let combinedID = "downloads"

    init() {
#if canImport(ActivityKit)
        disposeBag.bind {
            DownloadActivity.shared.$summary
                .removeDuplicates()
                .sink { [unowned self] summary in
                    Task { await self.show(summary) }
                }
        }
#endif
    }

    /// Updates closer together than this are skipped (the next one carries the latest numbers).
    private static let minimumInterval: TimeInterval = 2
    private var pending: DownloadActivity.Summary?
    private var isApplying = false
    private var lastUpdate: Date?
    private var lastCount = 0
    private let disposeBag = DisposeBag()
}

extension LiveActivityService {
    static func endAllLiveActivities() {
#if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            let semaphore = DispatchSemaphore(value: 0)
            Task.detached {
                print("Terminating live activities...")
                for activity in Activity<ProgressWidgetAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
                semaphore.signal()
            }
            semaphore.wait()
        }
#endif
    }
}

#if canImport(ActivityKit)
private extension LiveActivityService {
    /// Applies the latest summary; summaries that arrive meanwhile replace each other.
    func show(_ summary: DownloadActivity.Summary) async {
        pending = summary
        guard !isApplying else { return }
        isApplying = true
        while let next = pending {
            pending = nil
            await apply(next)
        }
        isApplying = false
    }

    func apply(_ summary: DownloadActivity.Summary) async {
        guard #available(iOS 16.2, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // One activity per download, from earlier versions.
        for activity in Activity<ProgressWidgetAttributes>.activities where activity.attributes.hash != Self.combinedID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }

        let current = Activity<ProgressWidgetAttributes>.activities.first { $0.attributes.hash == Self.combinedID }
        guard summary.count > 0 else {
            if let current { await current.end(nil, dismissalPolicy: .immediate) }
            lastUpdate = nil
            lastCount = 0
            return
        }

        let state = Self.contentState(for: summary)
        if let current {
            // A download starting or finishing shows right away; speed and progress every few seconds.
            if summary.count == lastCount, let lastUpdate, Date.now.timeIntervalSince(lastUpdate) < Self.minimumInterval { return }
            await current.update(.init(state: state, staleDate: .now + 60, relevanceScore: 5))
        } else {
            do {
                _ = try Activity<ProgressWidgetAttributes>.request(attributes: .init(hash: Self.combinedID),
                                                                   content: .init(state: state, staleDate: .now + 60, relevanceScore: 5),
                                                                   pushType: nil)
            } catch {
                // Only possible while the app is open; the next update tries again.
                print("Live Activity: \(error.localizedDescription)")
                return
            }
        }
        lastUpdate = .now
        lastCount = summary.count
    }

    static func contentState(for summary: DownloadActivity.Summary) -> ProgressWidgetAttributes.ContentState {
        let color = PreferencesStorage.shared.tintColor
        let data = try? NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: true)
        let title = summary.name ?? "\(summary.count) downloads"
        return .init(name: title,
                     state: summary.progress == nil && summary.speed == 0 ? .downloadingMetadata : .downloading,
                     progress: summary.progress ?? 0,
                     downSpeed: summary.speed,
                     upSpeed: 0,
                     timeRemainig: summary.secondsLeft.map(timeLeft) ?? "",
                     timeStamp: .now,
                     color: data)
    }

    /// "5 min left", "2 hr left".
    static func timeLeft(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "" }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds < 60 ? [.second] : seconds < 3600 ? [.minute] : [.hour, .minute]
        formatter.unitsStyle = .short
        formatter.maximumUnitCount = 1
        guard let text = formatter.string(from: seconds) else { return "" }
        return "\(text) left"
    }
}
#endif

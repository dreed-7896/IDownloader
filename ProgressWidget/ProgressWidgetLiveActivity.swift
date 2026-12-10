//
//  ProgressWidgetLiveActivity.swift
//  ProgressWidget
//
//  Created by Даниил Виноградов on 06.04.2024.
//
//  The downloads Live Activity: one for everything that's downloading. The lock screen shows the
//  overall progress ring, how many downloads (or the name of the only one), the combined speed
//  and the time left. The Dynamic Island shows the ring and the speed. Tapping opens Downloads.
//

#if canImport(ActivityKit)
import ActivityKit
import SwiftUI
import WidgetKit

extension ActivityViewContext<ProgressWidgetAttributes> {
    static var userDefaults: UserDefaults { .itorrentGroup }

    var tintColor: UIColor {
        if let colorData = state.color,
           let keyColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: colorData)
        {
            return keyColor
        } else {
            return Self.tintColor
        }
    }

    var tint: Color { Color(uiColor: tintColor) }

    /// Opens Downloads in the app.
    var downloadsURL: URL? { URL(string: "Pulled:downloads") }

    private static var tintColor: UIColor {
        guard let data = Self.userDefaults.data(forKey: "preferencesTintColor")
        else { return .tintColor }
        return (try? NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: data)) ?? .tintColor
    }
}

extension ProgressWidgetAttributes.ContentState {
    /// "42%".
    var percent: String { "\(Int((min(1, max(0, progress)) * 100).rounded(.down)))%" }

    /// "2.4 MB/s · 5 min left", or what it's waiting for while nothing moves.
    var detail: String {
        guard downSpeed > 0 else {
            return state == .downloadingMetadata ? "Starting…" : "Waiting…"
        }
        return timeRemainig.isEmpty ? downSpeed.compactSpeed : "\(downSpeed.compactSpeed) · \(timeRemainig)"
    }
}

struct ProgressWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        let config = ActivityConfiguration(for: ProgressWidgetAttributes.self) { context in
            // Lock screen and banner
            DownloadsActivityContent(context: context)
                .widgetURL(context.downloadsURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    DownloadsRing(progress: context.state.progress, tint: context.tint, lineWidth: 4, arrowSize: 14)
                        .frame(width: 44, height: 44)
                        .padding(.leading, 6)
                        .padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.percent)
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(context.tint)
                        .padding(.trailing, 6)
                        .padding(.top, 12)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(context.state.detail)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                DownloadsRing(progress: context.state.progress, tint: context.tint, lineWidth: 2.5, arrowSize: 8)
                    .frame(width: 20, height: 20)
            } compactTrailing: {
                Text(context.state.downSpeed > 0 ? context.state.downSpeed.compactSpeed : context.state.percent)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(context.tint)
                    .lineLimit(1)
            } minimal: {
                DownloadsRing(progress: context.state.progress, tint: context.tint, lineWidth: 2.5, arrowSize: 8)
                    .frame(width: 20, height: 20)
            }
            .widgetURL(context.downloadsURL)
            .keylineTint(context.tint)
        }

        if #available(iOS 18.0, *) {
            return config.supplementalActivityFamilies([.small])
        } else {
            return config
        }
    }
}

/// The lock screen layout, with a smaller one for the Apple Watch and CarPlay (iOS 18).
struct DownloadsActivityContent: View {
    let context: ActivityViewContext<ProgressWidgetAttributes>

    var body: some View {
        if #available(iOS 18, *) {
            DownloadsActivityFamilyContent(context: context)
        } else {
            DownloadsActivityLockScreen(context: context)
        }
    }
}

@available(iOS 18.0, *)
struct DownloadsActivityFamilyContent: View {
    @Environment(\.activityFamily) private var activityFamily
    let context: ActivityViewContext<ProgressWidgetAttributes>

    var body: some View {
        if activityFamily == .small {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    DownloadsRing(progress: context.state.progress, tint: context.tint, lineWidth: 3, arrowSize: 9)
                        .frame(width: 24, height: 24)
                    Text(context.state.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                HStack {
                    Text(context.state.downSpeed > 0 ? context.state.downSpeed.compactSpeed : context.state.detail)
                    Spacer(minLength: 4)
                    Text(context.state.percent)
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            .padding(10)
        } else {
            DownloadsActivityLockScreen(context: context)
        }
    }
}

struct DownloadsActivityLockScreen: View {
    let context: ActivityViewContext<ProgressWidgetAttributes>

    var body: some View {
        HStack(spacing: 14) {
            DownloadsRing(progress: context.state.progress, tint: context.tint, lineWidth: 4.5, arrowSize: 16)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(context.state.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(context.state.detail)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(context.state.percent)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(context.tint)
        }
        .padding(16)
    }
}

/// Overall progress as a ring, with a down arrow in the middle.
struct DownloadsRing: View {
    var progress: Double
    var tint: Color
    var lineWidth: CGFloat
    var arrowSize: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "arrow.down")
                .font(.system(size: arrowSize, weight: .bold))
                .foregroundStyle(tint)
        }
        .padding(lineWidth / 2)
    }
}
#endif

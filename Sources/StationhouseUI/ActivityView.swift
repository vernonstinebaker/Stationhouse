import SwiftUI
import StationhouseKit

public struct ActivityView: View {
    @Bindable var viewModel: StationhouseViewModel

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Activity")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Reachability state transitions recorded across all sites.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if viewModel.activityEvents.isEmpty {
                    GlassCard(cornerRadius: 16, padding: 28) {
                        ContentUnavailableView(
                            "No State Changes Yet",
                            systemImage: "waveform.path.ecg",
                            description: Text("Device online, sleeping, and offline transitions appear here.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(viewModel.activityEvents) { event in
                            GlassCard(cornerRadius: 14, padding: 14) {
                                HStack(spacing: 12) {
                                    StatusDot(
                                        color: StationhousePalette.statusColor(for: event.newReachability),
                                        size: 9,
                                        glow: event.newReachability == .online
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(event.deviceName)
                                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            TagBadge(viewModel.siteName(for: event.siteID), tint: .secondary)
                                        }
                                        HStack(spacing: 6) {
                                            Text(ReachabilityBadge.label(for: event.previousReachability))
                                                .foregroundStyle(.secondary)
                                            Image(systemName: "arrow.right")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.tertiary)
                                            Text(ReachabilityBadge.label(for: event.newReachability))
                                                .fontWeight(.semibold)
                                                .foregroundStyle(StationhousePalette.statusColor(for: event.newReachability))
                                        }
                                        .font(.caption)
                                    }
                                    Spacer()
                                    Text(relativeTime(event.timestamp))
                                        .font(.system(size: 11, weight: .medium, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func relativeTime(_ date: Date) -> String {
        let secs = max(0, Int(viewModel.now.timeIntervalSince(date)))
        if secs < 60 { return "\(secs)s ago" }
        let mins = secs / 60
        if mins < 60 { return "\(mins)m ago" }
        let hours = mins / 60
        if hours < 24 { return "\(hours)h ago" }
        return "\(hours / 24)d ago"
    }
}

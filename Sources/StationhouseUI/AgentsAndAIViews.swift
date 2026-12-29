import SwiftUI
import StationhouseKit

public struct AgentsView: View {
    @Bindable var viewModel: StationhouseViewModel

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Read-only telemetry agents and Tailscale peer paths with rolling 90-minute traffic.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                // Traffic Sparkline Card
                GlassCard(cornerRadius: 16, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionMicroLabel("Tailscale Traffic · Rolling 90 Min", systemImage: "waveform")
                            Spacer()
                            HStack(spacing: 14) {
                                Text("Rx \(DashboardFormatting.formatByteRate(viewModel.latestRxRate))")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(StationhousePalette.accentBright)
                                Text("Tx \(DashboardFormatting.formatByteRate(viewModel.latestTxRate))")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.orange)
                            }
                        }
                        SparklineView(
                            values: viewModel.trafficSeries.map(\.rxBytesPerSecond),
                            strokeColor: StationhousePalette.accentBright,
                            height: 68
                        )
                        SparklineView(
                            values: viewModel.trafficSeries.map(\.txBytesPerSecond),
                            strokeColor: .orange,
                            height: 36
                        )
                    }
                }

                SectionMicroLabel("Mesh Peers", systemImage: "point.3.connected.trianglepath.dotted")

                if viewModel.tailscalePeers.isEmpty {
                    GlassCard(cornerRadius: 16, padding: 24) {
                        ContentUnavailableView(
                            "No Tailscale Data",
                            systemImage: "network.slash",
                            description: Text("Tailscale CLI status is unavailable on this host.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(viewModel.tailscalePeers) { peer in
                            GlassCard(cornerRadius: 14, padding: 14) {
                                VStack(spacing: 8) {
                                    HStack(spacing: 12) {
                                        StatusDot(
                                            color: peer.isOnline ? StationhousePalette.statusColor(for: .online) : StationhousePalette.statusColor(for: .offline),
                                            size: 9,
                                            glow: peer.isOnline
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(peer.hostName)
                                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                                if peer.isExitNode {
                                                    TagBadge("Exit Node", tint: StationhousePalette.accent)
                                                }
                                            }
                                            Text(peer.os.isEmpty ? "Unknown OS" : peer.os)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("Rx \(DashboardFormatting.formatByteCount(peer.rxBytes)) · Tx \(DashboardFormatting.formatByteCount(peer.txBytes))")
                                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                            pathBadge(peer.path)
                                        }
                                    }
                                    if peer.isOnline,
                                       let samples = viewModel.trafficSeriesByPeer[peer.id],
                                       samples.count >= 2 {
                                        SparklineView(
                                            values: samples.map(\.rxBytesPerSecond),
                                            strokeColor: StationhousePalette.accentBright,
                                            height: 22
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func pathBadge(_ path: TailscalePeerPath) -> some View {
        switch path {
        case .thisDevice:
            StatusPill(path.displayLabel, color: StationhousePalette.accentBright)
        case .direct:
            StatusPill(path.displayLabel, color: StationhousePalette.statusColor(for: .online))
        case .peerRelay:
            StatusPill(path.displayLabel, color: StationhousePalette.accent)
        case .derp:
            StatusPill(path.displayLabel, color: StationhousePalette.statusColor(for: .sleeping))
        case .idle:
            StatusPill(path.displayLabel, color: .secondary)
        case .offline:
            StatusPill(path.displayLabel, color: StationhousePalette.statusColor(for: .offline))
        }
    }
}

public struct LocalAIView: View {
    @Bindable var viewModel: StationhouseViewModel

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    Text("Metadata-only probes (/v1/models, /api/tags, /props, /health). Never loads or wakes a model.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    StatusPill("Read-Only", color: StationhousePalette.accent)
                }

                if viewModel.localAIStatuses.isEmpty {
                    GlassCard(cornerRadius: 16, padding: 24) {
                        ContentUnavailableView(
                            "No AI Backends Configured",
                            systemImage: "cpu",
                            description: Text("Local AI endpoints discovered by a site collector appear here.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 340, maximum: 560), spacing: 14)], spacing: 14) {
                        ForEach(viewModel.localAIStatuses) { status in
                            GlassCard(cornerRadius: 16, padding: 16) {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(status.name)
                                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            Text(backendLabel(status.kind))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if status.authRequired {
                                            TagBadge("Auth Required", tint: .orange)
                                        }
                                        StatusPill(
                                            status.health.rawValue.capitalized,
                                            color: StationhousePalette.aiHealthColor(for: status.health)
                                        )
                                    }

                                    HStack(spacing: 16) {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("LOADED")
                                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                                .foregroundStyle(.tertiary)
                                            let isUnknownCount = status.health == .unreachable || status.health == .unknown || (status.authRequired && status.loadedModels.isEmpty)
                                            Text(isUnknownCount ? "--" : "\(status.loadedModels.count)")
                                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                        }
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("AVAILABLE")
                                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                                .foregroundStyle(.tertiary)
                                            Text(status.availableModelCount.map(String.init) ?? "--")
                                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                        }
                                        Spacer()
                                    }

                                    if status.loadedModels.isEmpty {
                                        Text(
                                            status.authRequired
                                                ? "Healthy — API key required to list models."
                                                : (status.health == .unreachable ? "Endpoint unreachable — no metadata available (--)." : "No models currently loaded.")
                                        )
                                            .font(.caption)
                                            .foregroundStyle(status.authRequired ? Color.orange : Color.secondary)
                                    } else {
                                        VStack(spacing: 6) {
                                            ForEach(status.loadedModels) { model in
                                                HStack {
                                                    Text(model.id)
                                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                        .lineLimit(1)
                                                        .truncationMode(.middle)
                                                    Spacer()
                                                    TagBadge("CTX \(DashboardFormatting.formatContextLength(model.contextLength))", tint: StationhousePalette.accent)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            }
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .frame(maxWidth: .infinity, minHeight: 170, maxHeight: .infinity, alignment: .topLeading)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func backendLabel(_ kind: LocalAIBackendKind) -> String {
        switch kind {
        case .llamaCpp: "llama.cpp"
        case .ollama: "Ollama"
        case .vLLM: "vLLM"
        case .openAICompatibleMLX: "OpenAI-Compatible MLX"
        case .tensorFold: "TensorFold"
        case .healthJSON: "Inference / Decision Server"
        }
    }
}

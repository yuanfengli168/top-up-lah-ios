//
//  ModelPickerView.swift
//  TopUpLah
//
//  UI to select and download the LLM that parses receipts.
//  Default: Qwen3-8B-INT4 (on-device, free).
//  Optional: Phi-3.5-mini, Llama-3.1-8B (on-device, free, slower/weaker).
//  Paid: GPT-4o or Claude (cloud, best accuracy, $4.99/mo IAP).
//

import SwiftUI

struct ModelInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    let sizeBytes: Int64
    let isInstalled: Bool
    let isPro: Bool
    let recommendation: Recommendation

    enum Recommendation {
        case recommended
        case ok
        case notRecommended
    }
}

struct ModelPickerView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var models: [ModelInfo] = []
    @State private var downloadingModel: String?
    @State private var downloadProgress: Double = 0
    @State private var showProUpgrade = false

    var body: some View {
        List {
            Section {
                ForEach(models) { model in
                    ModelRow(
                        model: model,
                        isDownloading: downloadingModel == model.id,
                        progress: downloadProgress,
                        onDownload: { Task { await download(model) } },
                        onUse: { selectModel(model) },
                        onUpgrade: { showProUpgrade = true }
                    )
                }
            } header: {
                Text("Receipt Parser Model")
            } footer: {
                Text("All on-device models are free. Cloud models (Pro) require a subscription.")
            }

            Section {
                HStack {
                    Text("Active model")
                    Spacer()
                    Text(appState.activeParser.name)
                        .foregroundStyle(.secondary)
                }
                if !appState.isModelLoaded {
                    Button("Load model") {
                        Task { await appState.loadModel() }
                    }
                }
            }
        }
        .navigationTitle("Model Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Done") { dismiss() }
            }
        }
        .task {
            await loadAvailableModels()
        }
        .sheet(isPresented: $showProUpgrade) {
            // TODO: StoreKit 2 IAP flow
            ProUpgradeView()
        }
    }

    // MARK: - Logic

    private func loadAvailableModels() async {
        // TODO: Check which models are actually downloaded on disk
        models = [
            ModelInfo(
                id: "qwen3-8b",
                name: "Qwen3-8B (4-bit)",
                description: "Best for Chinese + English. Recommended.",
                sizeBytes: 4_500_000_000,
                isInstalled: true,
                isPro: false,
                recommendation: .recommended
            ),
            ModelInfo(
                id: "phi-3.5-mini",
                name: "Phi-3.5-mini (4-bit)",
                description: "Faster, smaller, weaker Chinese. For older iPhones.",
                sizeBytes: 2_300_000_000,
                isInstalled: false,
                isPro: false,
                recommendation: .ok
            ),
            ModelInfo(
                id: "llama-3.1-8b",
                name: "Llama-3.1-8B (4-bit)",
                description: "English only, no Chinese support.",
                sizeBytes: 4_500_000_000,
                isInstalled: false,
                isPro: false,
                recommendation: .notRecommended
            ),
            ModelInfo(
                id: "gpt-4o",
                name: "GPT-4o (Cloud)",
                description: "Best accuracy, requires Pro subscription.",
                sizeBytes: 0,
                isInstalled: false,
                isPro: true,
                recommendation: .recommended
            ),
        ]
    }

    private func download(_ model: ModelInfo) async {
        downloadingModel = model.id
        downloadProgress = 0
        // TODO: Stream download from Hugging Face
        // for try await progress in downloadStream(model.downloadURL) {
        //     downloadProgress = progress
        // }
        // Save to ~/Library/Application Support/Models/<id>.mlx
        await loadAvailableModels()
        downloadingModel = nil
    }

    private func selectModel(_ model: ModelInfo) {
        // TODO: Swap the active parser
        // appState.activeParser = MLXReceiptParser(modelId: ...)
        Task { await appState.loadModel() }
    }
}

// MARK: - Model row

struct ModelRow: View {
    let model: ModelInfo
    let isDownloading: Bool
    let progress: Double
    let onDownload: () -> Void
    let onUse: () -> Void
    let onUpgrade: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    HStack {
                        Text(model.name).font(.headline)
                        if model.recommendation == .recommended {
                            Text("⭐ Recommended")
                                .font(.caption2)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.yellow.opacity(0.2))
                                .clipShape(Capsule())
                        }
                    }
                    Text(model.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if model.sizeBytes > 0 {
                        Text(formatBytes(model.sizeBytes))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if isDownloading {
                ProgressView(value: progress)
            } else {
                HStack {
                    if model.isInstalled {
                        Button("Use", action: onUse)
                            .buttonStyle(.borderedProminent)
                    } else if model.isPro {
                        Button("Upgrade to Pro", action: onUpgrade)
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("Download", action: onDownload)
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Pro upgrade view

struct ProUpgradeView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "sparkles")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("Top Up Lah Pro")
                    .font(.largeTitle.bold())
                Text("Use cloud AI models (GPT-4o, Claude) for the best accuracy on tricky receipts.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 12) {
                    ProFeature(text: "GPT-4o and Claude for best accuracy")
                    ProFeature(text: "Download alternative on-device models")
                    ProFeature(text: "Priority support")
                    ProFeature(text: "Future cloud features")
                }
                .padding()

                Spacer()

                Button {
                    // TODO: StoreKit 2 purchase
                } label: {
                    Text("Subscribe — $4.99/month")
                        .frame(maxWidth: .infinity)
                        .font(.headline)
                        .padding()
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button("Restore Purchases") {
                    // TODO: StoreKit 2 restore
                }
                .font(.caption)
            }
            .padding()
            .navigationTitle("Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct ProFeature: View {
    let text: String
    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(text)
            Spacer()
        }
    }
}

#Preview {
    NavigationStack {
        ModelPickerView()
            .environmentObject(AppState())
    }
}

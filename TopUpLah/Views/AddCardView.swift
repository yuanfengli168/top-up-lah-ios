//
//  AddCardView.swift
//  TopUpLah
//
//  Two-tab flow: Upload Screenshot (OCR + LLM) or Enter Manually.
//

import SwiftUI
import UIKit

struct AddCardView: View {
    @EnvironmentObject var appState: AppState
    let onBack: () -> Void
    let onSaved: () -> Void

    @State private var mode: Mode = .choose
    @State private var sourceImage: UIImage?
    @State private var ocrResult: OcrResult?
    @State private var isProcessing = false
    @State private var ocrError: String?

    // Form fields (editable after OCR)
    @State private var storeName = ""
    @State private var balanceText = ""
    @State private var bonusBalanceText = ""
    @State private var expiryDate: Date = Date().addingTimeInterval(86400 * 90)
    @State private var hasExpiry = false

    @State private var showingImagePicker = false
    @State private var showingCamera = false

    enum Mode { case choose, upload, manual }

    var body: some View {
        Form {
            Section {
                Button { showingCamera = true } label: {
                    Label("Take Photo", systemImage: "camera")
                }
                Button { showingImagePicker = true } label: {
                    Label("Choose from Library", systemImage: "photo.on.rectangle")
                }
                Button { mode = .manual } label: {
                    Label("Enter Manually", systemImage: "square.and.pencil")
                }
            } header: {
                Text("How do you want to add this card?")
            }

            if let image = sourceImage {
                Section("Photo") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 200)
                }
            }

            if isProcessing {
                Section {
                    HStack {
                        ProgressView()
                        Text("Processing with Apple Vision + Qwen3...")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let error = ocrError {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                }
            }

            if let ocr = ocrResult {
                Section {
                    DisclosureGroup("Detected text (raw OCR)") {
                        Text(ocr.fullText.isEmpty
                             ? ocr.lines.map(\.text).joined(separator: "\n")
                             : ocr.fullText)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                } header: {
                    Text("OCR (\(ocr.lines.count) lines)")
                } footer: {
                    Text("Used to pre-fill the form below. Please verify before saving.")
                }
            }

            if ocrResult != nil || mode == .manual {
                Section("Card Details") {
                    TextField("Store Name (e.g. Haidilao)", text: $storeName)
                    TextField("Balance (SGD)", text: $balanceText)
                        .keyboardType(.decimalPad)
                    TextField("Bonus Balance (SGD, optional)", text: $bonusBalanceText)
                        .keyboardType(.decimalPad)
                    Toggle("Has expiry date", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("Expiry Date", selection: $expiryDate, displayedComponents: .date)
                    }
                }

                Section {
                    Button(action: save) {
                        Text("Save Card")
                            .frame(maxWidth: .infinity)
                            .fontWeight(.semibold)
                    }
                    .disabled(!canSave)
                }
            }
        }
        .navigationTitle("Add Card")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Cancel") { onBack() }
            }
        }
        .sheet(isPresented: $showingImagePicker) {
            ImagePicker(sourceType: .photoLibrary) { image in
                sourceImage = image
                Task { await processImage(image) }
            }
        }
        .sheet(isPresented: $showingCamera) {
            ImagePicker(sourceType: .camera) { image in
                sourceImage = image
                Task { await processImage(image) }
            }
        }
    }

    // MARK: - Logic

    private var canSave: Bool {
        !storeName.isEmpty &&
        Double(balanceText) != nil &&
        (Double(balanceText) ?? 0) >= 0
    }

    private func processImage(_ image: UIImage) async {
        isProcessing = true
        ocrError = nil
        defer { isProcessing = false }

        do {
            // Stage 1: OCR
            let ocr = try await appState.ocrService.recognizeText(in: image)
            self.ocrResult = ocr
            print("OCR detected \(ocr.lines.count) lines")

            // Stage 2: LLM parsing
            // While the MLX model is stubbed, parse() does a heuristic pre-fill
            // and won't throw. We still surface any unexpected failure here.
            let parsed = try await appState.parseReceipt(ocr: ocr)

            // Populate form
            if let name = parsed.storeName, !name.isEmpty {
                self.storeName = name
            }
            if let balance = parsed.balance {
                self.balanceText = String(format: "%.2f", balance)
            }
            if let bonus = parsed.bonusBalance {
                self.bonusBalanceText = String(format: "%.2f", bonus)
            }
            if let date = parsed.expiryDateValue {
                self.expiryDate = date
                self.hasExpiry = true
            }
        } catch {
            // Real failures (camera permission, Vision error, no text) — show
            // the error. Heuristic parse failures won't land here.
            ocrError = "Failed to read receipt: \(error.localizedDescription). Please enter manually."
        }
    }

    private func save() {
        guard let balance = Double(balanceText) else { return }
        let bonusBalance = Double(bonusBalanceText) ?? 0

        let card = Card(
            storeName: storeName,
            balance: Int((balance * 100).rounded()),
            bonusBalance: Int((bonusBalance * 100).rounded()),
            expiryDate: hasExpiry ? expiryDate : nil
        )

        Task {
            await appState.addCard(card)
            onSaved()
        }
    }
}

// MARK: - UIImagePickerController wrapper

struct ImagePicker: UIViewControllerRepresentable {
    let sourceType: UIImagePickerController.SourceType
    let onImagePicked: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        init(_ parent: ImagePicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

#Preview {
    NavigationStack {
        AddCardView(onBack: {}, onSaved: {})
            .environmentObject(AppState())
    }
}

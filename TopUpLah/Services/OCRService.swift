//
//  OCRService.swift
//  TopUpLah
//
//  Wraps Apple Vision framework for receipt OCR. Returns structured OcrResult
//  with text + bounding boxes + confidence.
//

import Foundation
import Vision
import UIKit
import CoreImage

actor OCRService {
    static let shared = OCRService()

    /// Default recognition languages (English + Simplified Chinese + Traditional)
    static let defaultLanguages = ["en-US", "zh-Hans", "zh-Hant"]

    /// Recognize text in an image. Returns lines in top-to-bottom order.
    func recognizeText(
        in image: UIImage,
        languages: [String] = defaultLanguages
    ) async throws -> OcrResult {
        guard let cgImage = image.cgImage else {
            throw OCRError.invalidImage
        }

        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: OCRError.visionFailed(error.localizedDescription))
                    return
                }

                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(throwing: OCRError.visionFailed("No observations"))
                    return
                }

                // Extract lines, sorted top-to-bottom.
                // Vision returns coordinates with origin at bottom-left, y axis pointing up
                // → higher minY = closer to top of image.
                // NOTE: we break this into multiple statements instead of one chain
                // because Swift 6's type checker can't infer `ElementOfResult` for
                // `compactMap` when its result is then `sorted` and `enumerated().map`ed.
                let unsorted: [OcrLine] = observations.enumerated().compactMap { (i, obs) -> OcrLine? in
                    guard let candidate = obs.topCandidates(1).first else { return nil }
                    return OcrLine(
                        index: i,
                        text: candidate.string,
                        boundingBox: obs.boundingBox,
                        confidence: candidate.confidence
                    )
                }
                let sortedLines = unsorted.sorted { lhs, rhs in
                    lhs.boundingBox.minY > rhs.boundingBox.minY
                }
                let lines: [OcrLine] = sortedLines.enumerated().map { (newIndex, line) in
                    OcrLine(
                        index: newIndex,
                        text: line.text,
                        boundingBox: line.boundingBox,
                        confidence: line.confidence
                    )
                }

                if lines.isEmpty {
                    continuation.resume(throwing: OCRError.noTextDetected)
                    return
                }

                let result = OcrResult(
                    lines: lines,
                    imageSize: imageSize,
                    languageHints: languages
                )
                continuation.resume(returning: result)
            }

            // Configure for accuracy over speed
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false  // receipts don't need spellcheck
            request.recognitionLanguages = languages
            request.minimumTextHeight = 0.005        // very small text OK

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: OCRError.visionFailed(error.localizedDescription))
            }
        }
    }
}

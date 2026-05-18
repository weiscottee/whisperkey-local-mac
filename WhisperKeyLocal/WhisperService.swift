import Foundation

enum WhisperError: LocalizedError {
    case invalidResponse
    case apiError(String)
    case conversionFailed
    case serverNotRunning

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "空的转写结果"
        case .apiError(let msg): return msg
        case .conversionFailed: return "音频格式转换失败"
        case .serverNotRunning: return "Whisper 服务未启动"
        }
    }
}

struct WhisperService {

    private static let serverURL = "http://127.0.0.1:8178/inference"
    private static let log = ErrorLogger.shared

    /// Convert m4a to 16kHz mono wav (required by whisper.cpp)
    private static func convertToWav(inputURL: URL) throws -> URL {
        let wavURL = inputURL.deletingPathExtension().appendingPathExtension("wav")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        process.arguments = [
            inputURL.path,
            wavURL.path,
            "-d", "LEI16",
            "-f", "WAVE",
            "-r", "16000",
            "-c", "1"
        ]

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw WhisperError.conversionFailed
        }

        return wavURL
    }

    static func transcribe(fileURL: URL, prompt: String? = nil) async throws -> String {
        let startTime = CFAbsoluteTimeGetCurrent()

        // Convert m4a → wav if needed
        let wavURL: URL
        if fileURL.pathExtension.lowercased() == "wav" {
            wavURL = fileURL
        } else {
            log.info("Converting \(fileURL.lastPathComponent) to WAV...", module: "WhisperService")
            wavURL = try convertToWav(inputURL: fileURL)
            let convTime = CFAbsoluteTimeGetCurrent() - startTime
            log.info("Audio conversion took \(String(format: "%.2f", convTime))s", module: "WhisperService")
        }

        // Send WAV to whisper-server via HTTP
        let wavData = try Data(contentsOf: wavURL)
        let boundary = UUID().uuidString
        var request = URLRequest(url: URL(string: serverURL)!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        var body = Data()
        // File part
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(wavData)
        body.append("\r\n".data(using: .utf8)!)
        // response_format part
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"response_format\"\r\n\r\n".data(using: .utf8)!)
        body.append("text\r\n".data(using: .utf8)!)
        // prompt part
        if let prompt, !prompt.isEmpty {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"prompt\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(prompt)\r\n".data(using: .utf8)!)
            log.info("Using custom prompt: \"\(prompt.prefix(80))\"", module: "WhisperService")
        }
        // End
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        log.info("Sending to whisper-server (\(wavData.count) bytes)...", module: "WhisperService")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            log.error("whisper-server request failed: \(error.localizedDescription)", module: "WhisperService")
            throw WhisperError.serverNotRunning
        }

        let elapsed = CFAbsoluteTimeGetCurrent() - startTime

        // Clean up wav file if we created it
        if wavURL != fileURL {
            try? FileManager.default.removeItem(at: wavURL)
        }

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            log.error("whisper-server returned non-200 after \(String(format: "%.2f", elapsed))s", module: "WhisperService")
            throw WhisperError.apiError("Whisper server error")
        }

        let text = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if text.isEmpty {
            log.error("Empty transcription after \(String(format: "%.2f", elapsed))s", module: "WhisperService")
            throw WhisperError.invalidResponse
        }

        // Convert Traditional Chinese → Simplified Chinese
        let result = text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text

        log.info("Transcription: \"\(result.prefix(80))\" (\(result.count) chars) in \(String(format: "%.2f", elapsed))s", module: "WhisperService")
        return result
    }
}

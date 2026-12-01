import AVFoundation
import Speech

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

/// Apple's Speech framework over a file, on the device only.
///
/// The Dart side streams the sound in: `begin` opens a temporary WAV file
/// (16 kHz mono), `append` writes samples to it, `finish` closes it, runs
/// an `SFSpeechURLRecognitionRequest` with `requiresOnDeviceRecognition`
/// over it and answers every utterance with its words; `abort` stops a
/// recognition or drops the file. The file is deleted when the request ends.
public class TomMediaTranscribeApplePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(
      name: "tom_media_transcribe_apple", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(TomMediaTranscribeApplePlugin(), channel: channel)
  }

  private var files: [Int: (url: URL, file: AVAudioFile)] = [:]
  private var running: [Int: RecognitionCollector] = [:]
  private var next = 0

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "capabilities":
      capabilities(locale: args["locale"] as? String ?? "en-US", result: result)
    case "begin":
      begin(result: result)
    case "append":
      append(args, result: result)
    case "finish":
      finish(args, result: result)
    case "abort":
      abort(args["id"] as? Int ?? -1)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Whether a request for [locale] can run now, and why not. Asks for no
  /// permission: an undecided permission is asked for by `finish`.
  private func capabilities(locale: String, result: @escaping FlutterResult) {
    switch SFSpeechRecognizer.authorizationStatus() {
    case .denied:
      result(["available": false, "code": "permissionRefused",
              "reason": "Speech recognition is not allowed for this application."])
      return
    case .restricted:
      result(["available": false, "code": "permissionRefused",
              "reason": "Speech recognition is restricted on this device."])
      return
    default:
      break
    }
    guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)) else {
      result(["available": false, "code": "unsupported",
              "reason": "The system has no speech recognizer for \(locale)."])
      return
    }
    guard recognizer.supportsOnDeviceRecognition else {
      result(["available": false, "code": "unavailable",
              "reason": "The speech recognizer for \(locale) does not run on this device; "
                + "recognition on Apple's servers is not used."])
      return
    }
    guard recognizer.isAvailable else {
      result(["available": false, "code": "unavailable",
              "reason": "The speech recognizer for \(locale) is not available now "
                + "(on macOS, Dictation must be on in System Settings)."])
      return
    }
    result(["available": true])
  }

  private func begin(result: @escaping FlutterResult) {
    let id = next
    next += 1
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("tom_media_transcribe_\(ProcessInfo.processInfo.globallyUniqueString).wav")
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: 16000.0,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
    ]
    do {
      let file = try AVAudioFile(
        forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32,
        interleaved: false)
      files[id] = (url, file)
      result(id)
    } catch {
      result(FlutterError(code: "failed", message: "The sound cannot be written for the "
        + "recognizer.", details: error.localizedDescription))
    }
  }

  private func append(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? Int, let entry = files[id],
      let typed = args["samples"] as? FlutterStandardTypedData
    else {
      result(FlutterError(code: "failed", message: "No sound is being written.", details: nil))
      return
    }
    let count = typed.data.count / 4
    guard count > 0 else {
      result(nil)
      return
    }
    guard let buffer = AVAudioPCMBuffer(
      pcmFormat: entry.file.processingFormat, frameCapacity: AVAudioFrameCount(count))
    else {
      result(FlutterError(code: "failed", message: "No buffer for the sound.", details: nil))
      return
    }
    buffer.frameLength = AVAudioFrameCount(count)
    typed.data.withUnsafeBytes { raw in
      let floats = raw.bindMemory(to: Float.self)
      buffer.floatChannelData![0].update(from: floats.baseAddress!, count: count)
    }
    do {
      try entry.file.write(from: buffer)
      result(nil)
    } catch {
      result(FlutterError(code: "failed", message: "The sound cannot be written for the "
        + "recognizer.", details: error.localizedDescription))
    }
  }

  private func finish(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? Int, let entry = files.removeValue(forKey: id) else {
      result(FlutterError(code: "failed", message: "No sound was written.", details: nil))
      return
    }
    let url = entry.url
    let locale = args["locale"] as? String ?? "en-US"
    // The header is written when the file is closed: explicitly where the
    // system can, else when the last reference goes, which is when this
    // function returns, before the authorization below answers.
    if #available(iOS 18.0, macOS 15.0, *) {
      entry.file.close()
    }
    SFSpeechRecognizer.requestAuthorization { status in
      DispatchQueue.main.async {
        guard status == .authorized else {
          try? FileManager.default.removeItem(at: url)
          result(FlutterError(code: "permissionRefused",
            message: "Speech recognition is not allowed for this application.",
            details: "authorization status \(status.rawValue)"))
          return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)) else {
          try? FileManager.default.removeItem(at: url)
          result(FlutterError(code: "unsupported",
            message: "The system has no speech recognizer for \(locale).", details: nil))
          return
        }
        guard recognizer.supportsOnDeviceRecognition else {
          try? FileManager.default.removeItem(at: url)
          result(FlutterError(code: "unavailable",
            message: "The speech recognizer for \(locale) does not run on this device.",
            details: "recognition on Apple's servers is not used"))
          return
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.requiresOnDeviceRecognition = true
        if #available(iOS 16.0, macOS 13.0, *) {
          request.addsPunctuation = true
        }
        let collector = RecognitionCollector { answer in
          self.running.removeValue(forKey: id)
          try? FileManager.default.removeItem(at: url)
          result(answer)
        }
        self.running[id] = collector
        collector.task = recognizer.recognitionTask(with: request, delegate: collector)
      }
    }
  }

  private func abort(_ id: Int) {
    if let entry = files.removeValue(forKey: id) {
      try? FileManager.default.removeItem(at: entry.url)
    }
    running[id]?.task?.cancel()
  }
}

/// Collects every utterance of a file: the recognizer finishes one
/// recognition per stretch of speech, then the whole task. A request that
/// kept only the last result would lose every sentence but the last.
private class RecognitionCollector: NSObject, SFSpeechRecognitionTaskDelegate {
  init(done: @escaping (Any?) -> Void) {
    self.done = done
  }

  let done: (Any?) -> Void
  var task: SFSpeechRecognitionTask?
  private var utterances: [[String: Any]] = []
  private var answered = false

  func speechRecognitionTask(
    _ task: SFSpeechRecognitionTask,
    didFinishRecognition recognitionResult: SFSpeechRecognitionResult
  ) {
    var words: [[String: Any]] = []
    for segment in recognitionResult.bestTranscription.segments {
      words.append([
        "text": segment.substring, "start": segment.timestamp,
        "end": segment.timestamp + segment.duration,
        "confidence": Double(segment.confidence),
      ])
    }
    utterances.append([
      "text": recognitionResult.bestTranscription.formattedString, "words": words,
    ])
  }

  func speechRecognitionTask(
    _ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool
  ) {
    if answered { return }
    answered = true
    let error = task.error
    let cancelled = task.state == .canceling || task.isCancelled
    DispatchQueue.main.async {
      if cancelled {
        self.done(FlutterError(code: "cancelled", message: "cancelled", details: nil))
      } else if !successfully && self.utterances.isEmpty {
        let ns = error as NSError?
        // No speech in the file is an empty transcript, not a failure.
        if ns?.domain == "kAFAssistantErrorDomain" && ns?.code == 1110 {
          self.done(["utterances": []])
        } else {
          self.done(FlutterError(
            code: "failed",
            message: error?.localizedDescription ?? "The recognition failed.",
            details: ns.map { "\($0.domain) \($0.code)" }))
        }
      } else {
        self.done(["utterances": self.utterances])
      }
      self.task = nil
    }
  }
}

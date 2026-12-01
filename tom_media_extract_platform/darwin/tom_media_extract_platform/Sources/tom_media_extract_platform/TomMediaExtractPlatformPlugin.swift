import AVFoundation
import ImageIO
import UniformTypeIdentifiers

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

/// A failure with the code the Dart side maps to a typed error:
/// `unsupported` (AVFoundation cannot read the file), `notFound`, `failed`.
private struct ExtractError: Error {
  let code: String
  let message: String
  init(_ code: String, _ message: String) {
    self.code = code
    self.message = message
  }
}

/// Sound and still frames out of media files with AVFoundation, for macOS
/// and iOS from one source. Every call runs on a serial queue of its own;
/// readers stay open between calls under a handle.
///
/// - Sound: a sound file through `AVAudioFile`, which seeks to the sample;
///   anything else through `AVAssetReader` at the rate asked for. Each block
///   says its first frame's position, from the samples' presentation time.
/// - Frames: `AVAssetImageGenerator`, with zero tolerance for an exact frame,
///   kept open for a strip; JPEG or PNG through ImageIO.
public class TomMediaExtractPlatformPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(
      name: "tom_media_extract_platform", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(TomMediaExtractPlatformPlugin(), channel: channel)
  }

  private let queue = DispatchQueue(label: "tom_media_extract_platform", qos: .userInitiated)
  private var nextHandle = 1
  private var audioReaders: [Int: AudioReader] = [:]
  private var frameReaders: [Int: AVAssetImageGenerator] = [:]
  private var wavFiles: [Int: (handle: FileHandle, bytes: Int)] = [:]

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async {
      do {
        let value = try self.run(call.method, args)
        DispatchQueue.main.async { result(value) }
      } catch let error as ExtractError {
        DispatchQueue.main.async {
          result(FlutterError(code: error.code, message: error.message, details: nil))
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "failed", message: "\(error)", details: nil))
        }
      }
    }
  }

  private func url(_ args: [String: Any]) throws -> URL {
    guard let path = args["path"] as? String else {
      throw ExtractError("failed", "path is missing")
    }
    if path.hasPrefix("file:") || path.hasPrefix("http:") || path.hasPrefix("https:") {
      guard let url = URL(string: path) else { throw ExtractError("failed", "not a URL: \(path)") }
      return url
    }
    guard FileManager.default.fileExists(atPath: path) else {
      throw ExtractError("notFound", "there is no file at \(path)")
    }
    return URL(fileURLWithPath: path)
  }

  private func handleArg(_ args: [String: Any]) -> Int { args["handle"] as? Int ?? 0 }

  private func newHandle() -> Int {
    defer { nextHandle += 1 }
    return nextHandle
  }

  private func run(_ method: String, _ args: [String: Any]) throws -> Any? {
    switch method {
    case "capabilities":
      return ["requirements": [String]()]
    case "stage":
      guard let bytes = args["bytes"] as? FlutterStandardTypedData else {
        throw ExtractError("failed", "bytes are missing")
      }
      let name = (args["name"] as? String ?? "media").replacingOccurrences(of: "/", with: "_")
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
        "tom_media_extract_platform", isDirectory: true)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let file = folder.appendingPathComponent("\(UUID().uuidString)_\(name)")
      try bytes.data.write(to: file)
      return ["path": file.path]
    case "info":
      return try info(url(args))
    case "audioOpen":
      let reader = try openAudio(
        url(args), startUs: (args["startUs"] as? NSNumber)?.int64Value ?? 0)
      let handle = newHandle()
      audioReaders[handle] = reader
      // AVAudioFile seeks to any frame and AVAssetReader stamps each buffer
      // exactly: the positions need no codec grid.
      return [
        "handle": handle, "sampleRate": reader.rate, "channels": reader.channels,
        "positionsExact": true,
      ]
    case "audioRead":
      guard let reader = audioReaders[handleArg(args)] else {
        throw ExtractError("failed", "the sound reader is closed")
      }
      guard let block = try reader.read(frames: args["frames"] as? Int ?? 16000) else {
        return [String: Any]()
      }
      let data = block.samples.withUnsafeBufferPointer { Data(buffer: $0) }
      return ["position": block.position, "samples": FlutterStandardTypedData(float32: data)]
    case "audioClose":
      audioReaders.removeValue(forKey: handleArg(args))?.close()
      return nil
    case "framesOpen":
      let asset = AVURLAsset(url: try url(args))
      if asset.tracks(withMediaType: .video).isEmpty {
        throw ExtractError(
          "unsupported", "AVFoundation finds no video track in this file (\(containerOf(asset.url)))")
      }
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      let handle = newHandle()
      frameReaders[handle] = generator
      return ["handle": handle]
    case "frameAt":
      guard let generator = frameReaders[handleArg(args)] else {
        throw ExtractError("failed", "the frame reader is closed")
      }
      return try frame(
        generator, timeUs: (args["timeUs"] as? NSNumber)?.int64Value ?? 0,
        exact: args["exact"] as? Bool ?? true, maxWidth: args["maxWidth"] as? Int ?? 0,
        png: args["png"] as? Bool ?? false)
    case "framesClose":
      frameReaders.removeValue(forKey: handleArg(args))
      return nil
    case "wavOpen":
      guard let path = args["path"] as? String else { throw ExtractError("failed", "path is missing") }
      guard FileManager.default.createFile(atPath: path, contents: Data(count: 44)),
        let file = FileHandle(forWritingAtPath: path)
      else { throw ExtractError("failed", "cannot write \(path)") }
      file.seekToEndOfFile()
      let handle = newHandle()
      wavFiles[handle] = (file, 0)
      return ["handle": handle]
    case "wavWrite":
      let handle = handleArg(args)
      guard let wav = wavFiles[handle], let bytes = args["bytes"] as? FlutterStandardTypedData
      else { throw ExtractError("failed", "the WAV file is closed") }
      wav.handle.write(bytes.data)
      wavFiles[handle] = (wav.handle, wav.bytes + bytes.data.count)
      return nil
    case "wavClose":
      guard let wav = wavFiles.removeValue(forKey: handleArg(args)) else { return ["size": 0] }
      wav.handle.seek(toFileOffset: 0)
      wav.handle.write(
        wavHeader(
          dataBytes: wav.bytes, rate: args["sampleRate"] as? Int ?? 16000,
          channels: args["channels"] as? Int ?? 1))
      wav.handle.closeFile()
      return ["size": 44 + wav.bytes]
    default:
      throw ExtractError("failed", "no method \(method)")
    }
  }

  private func fourCharacters(_ track: AVAssetTrack) -> String? {
    guard let first = track.formatDescriptions.first else { return nil }
    let code = CMFormatDescriptionGetMediaSubType(first as! CMFormatDescription)
    let characters = [24, 16, 8, 0].map { shift in
      Character(UnicodeScalar(UInt8(truncatingIfNeeded: code >> UInt32(shift))))
    }
    return String(characters).trimmingCharacters(in: .whitespaces)
  }

  private func info(_ url: URL) throws -> [String: Any] {
    let asset = AVURLAsset(url: url)
    let video = asset.tracks(withMediaType: .video).first
    let audio = asset.tracks(withMediaType: .audio).first
    if video == nil, audio == nil {
      throw ExtractError(
        "unsupported",
        "AVFoundation finds no audio or video track in this file (\(containerOf(url)))")
    }
    var out: [String: Any] = [
      "durationUs": Int64(CMTimeGetSeconds(asset.duration) * 1_000_000),
      "hasVideo": video != nil,
      "hasAudio": audio != nil,
      "container": containerOf(url),
    ]
    if url.isFileURL,
      let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
    {
      out["sizeBytes"] = size.int64Value
    }
    if let video = video {
      let size = video.naturalSize.applying(video.preferredTransform)
      out["width"] = Int(abs(size.width))
      out["height"] = Int(abs(size.height))
      out["frameRate"] = Double(video.nominalFrameRate)
      if let codec = fourCharacters(video) { out["videoCodec"] = codec }
    }
    if let audio = audio {
      if let codec = fourCharacters(audio) { out["audioCodec"] = codec }
      if let first = audio.formatDescriptions.first,
        let basic = CMAudioFormatDescriptionGetStreamBasicDescription(
          first as! CMAudioFormatDescription)?.pointee
      {
        out["sampleRate"] = Int(basic.mSampleRate)
        out["channels"] = Int(basic.mChannelsPerFrame)
      }
    }
    return out
  }

  /// How AVAudioFile's frames lie on the movie's timeline, where they do not
  /// start together: `delay`, the frames of silence before the sound starts
  /// (an empty edit, which AVAudioFile leaves out), and `skip`, the frames it
  /// hands out before the media starts, with the media's `length` (an edit
  /// list it leaves unapplied: it applies an MP4's, not a QuickTime file's,
  /// whose codec priming, 1024 frames for AAC, it then hands out first;
  /// recognised by the file being longer than the track by the edit's start).
  private func editOf(_ asset: AVURLAsset, file: AVAudioFile) -> FileEdit {
    guard let track = asset.tracks(withMediaType: .audio).first,
      let segment = track.segments.first(where: { !$0.isEmpty })
    else { return FileEdit() }
    let rate = file.processingFormat.sampleRate
    var edit = FileEdit()
    edit.delay = max(
      0, Int64((CMTimeGetSeconds(segment.timeMapping.target.start) * rate).rounded()))
    let skip = Int64((CMTimeGetSeconds(segment.timeMapping.source.start) * rate).rounded())
    let length = Int64((CMTimeGetSeconds(segment.timeMapping.target.duration) * rate).rounded())
    if skip > 0, file.length - length >= skip - 1 {
      edit.skip = skip
      edit.end = min(file.length, skip + length)
    }
    return edit
  }

  private func openAudio(_ url: URL, startUs: Int64) throws -> AudioReader {
    if url.isFileURL, let file = try? AVAudioFile(
      forReading: url, commonFormat: .pcmFormatFloat32, interleaved: true)
    {
      return try FileAudioReader(
        file: file, startUs: startUs, edit: editOf(AVURLAsset(url: url), file: file))
    }
    let asset = AVURLAsset(url: url)
    guard let track = asset.tracks(withMediaType: .audio).first else {
      if asset.tracks(withMediaType: .video).isEmpty {
        throw ExtractError(
          "unsupported",
          "AVFoundation finds no audio or video track in this file (\(containerOf(url)))")
      }
      throw ExtractError("unsupported", "the file has no audio track AVFoundation can read")
    }
    return try AssetAudioReader(asset: asset, track: track, startUs: startUs)
  }

  private func frame(
    _ generator: AVAssetImageGenerator, timeUs: Int64, exact: Bool, maxWidth: Int, png: Bool
  ) throws -> [String: Any] {
    generator.maximumSize =
      maxWidth > 0 ? CGSize(width: maxWidth, height: maxWidth * 8) : .zero
    if exact {
      generator.requestedTimeToleranceBefore = .zero
      generator.requestedTimeToleranceAfter = .zero
    } else {
      generator.requestedTimeToleranceBefore = .positiveInfinity
      generator.requestedTimeToleranceAfter = .positiveInfinity
    }
    var actual = CMTime.zero
    let image: CGImage
    do {
      image = try generator.copyCGImage(
        at: CMTime(value: timeUs, timescale: 1_000_000), actualTime: &actual)
    } catch {
      throw ExtractError("failed", "no frame at \(Double(timeUs) / 1_000_000) s: \(error)")
    }
    let data = NSMutableData()
    let type = png ? "public.png" : "public.jpeg"
    guard let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
      throw ExtractError("failed", "no \(png ? "PNG" : "JPEG") encoder")
    }
    CGImageDestinationAddImage(
      destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw ExtractError("failed", "the picture could not be written")
    }
    return [
      "bytes": FlutterStandardTypedData(bytes: data as Data),
      "timeUs": Int64((CMTimeGetSeconds(actual) * 1_000_000).rounded()),
      "width": image.width,
      "height": image.height,
    ]
  }

  private func wavHeader(dataBytes: Int, rate: Int, channels: Int) -> Data {
    var header = Data()
    func append32(_ value: Int) {
      let little = UInt32(truncatingIfNeeded: value).littleEndian
      withUnsafeBytes(of: little) { header.append(contentsOf: $0) }
    }
    func append16(_ value: Int) {
      let little = UInt16(truncatingIfNeeded: value).littleEndian
      withUnsafeBytes(of: little) { header.append(contentsOf: $0) }
    }
    header.append(contentsOf: Array("RIFF".utf8))
    append32(36 + dataBytes)
    header.append(contentsOf: Array("WAVEfmt ".utf8))
    append32(16)
    append16(1)
    append16(channels)
    append32(rate)
    append32(rate * channels * 2)
    append16(channels * 2)
    append16(16)
    header.append(contentsOf: Array("data".utf8))
    append32(dataBytes)
    return header
  }
}

/// The container by the file's name, for the messages and `info`.
private func containerOf(_ url: URL) -> String {
  let ext = url.pathExtension.lowercased()
  switch ext {
  case "m4a", "m4v", "mp4": return "mp4"
  case "mov", "qt": return "mov"
  case "mkv": return "matroska"
  case "": return "unknown"
  default: return ext
  }
}

/// An open sound reader: blocks of interleaved 32-bit float samples, each
/// with its first frame's position from the start of the media.
private protocol AudioReader: AnyObject {
  var rate: Int { get }
  var channels: Int { get }
  func read(frames: Int) throws -> (position: Int64, samples: [Float])?
  func close()
}

/// A sound file through `AVAudioFile`: it seeks to the sample. The sound is
/// given at the file's own rate.
/// Where AVAudioFile's frames lie on the movie's timeline (see `editOf`).
struct FileEdit {
  var delay: Int64 = 0
  var skip: Int64 = 0
  var end: Int64? = nil
}

private final class FileAudioReader: AudioReader {
  let file: AVAudioFile
  let rate: Int
  let channels: Int
  /// The file's frames before the media starts (an unapplied edit list).
  let skip: Int64
  /// Where the media ends in the file's frames.
  let end: Int64
  /// The movie's frames before the sound starts (an empty edit).
  let delay: Int64

  init(file: AVAudioFile, startUs: Int64, edit: FileEdit) throws {
    self.file = file
    rate = Int(file.processingFormat.sampleRate)
    channels = Int(file.processingFormat.channelCount)
    skip = edit.skip
    end = edit.end ?? file.length
    delay = edit.delay
    let start = AVAudioFramePosition(Double(startUs) / 1_000_000 * Double(rate))
    file.framePosition = min(max(0, start - delay) + skip, end)
  }

  func read(frames: Int) throws -> (position: Int64, samples: [Float])? {
    let position = file.framePosition
    if position >= end { return nil }
    let count = AVAudioFrameCount(min(Int64(frames), end - position))
    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count)
    else { throw ExtractError("failed", "no buffer for \(count) frames") }
    try file.read(into: buffer, frameCount: count)
    if buffer.frameLength == 0 { return nil }
    guard let data = buffer.floatChannelData else {
      throw ExtractError("failed", "the file gives no float samples")
    }
    let samples = Array(
      UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength) * channels))
    return (Int64(position) - skip + delay, samples)
  }

  func close() {}
}

/// Any media through `AVAssetReader`, decoded at the track's own rate and
/// channel count (named only up to two channels: with more AVFoundation
/// would ask for their layout).
private final class AssetAudioReader: AudioReader {
  let reader: AVAssetReader
  let output: AVAssetReaderTrackOutput
  let rate: Int
  let channels: Int
  private var pending: [Float] = []
  private var pendingPosition: Int64 = 0
  private var ended = false

  init(asset: AVURLAsset, track: AVAssetTrack, startUs: Int64) throws {
    var sourceRate = 44100
    var sourceChannels = 2
    if let first = track.formatDescriptions.first,
      let basic = CMAudioFormatDescriptionGetStreamBasicDescription(
        first as! CMAudioFormatDescription)?.pointee
    {
      sourceRate = Int(basic.mSampleRate)
      sourceChannels = Int(basic.mChannelsPerFrame)
    }
    var settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    // The track's own rate: the Dart side resamples exactly, where
    // AVFoundation's converter puts the sound a fraction of a sample off and
    // ends it short.
    if sourceChannels <= 2 {
      settings[AVSampleRateKey] = sourceRate
      settings[AVNumberOfChannelsKey] = sourceChannels
    }
    rate = sourceRate
    channels = sourceChannels
    do {
      reader = try AVAssetReader(asset: asset)
    } catch {
      throw ExtractError("unsupported", "AVFoundation cannot read this file: \(error)")
    }
    output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    reader.add(output)
    // Only the start goes into the time range: with a duration as well,
    // AVFoundation ends a FLAC range that does not start at 0 seconds early.
    if startUs > 0 {
      reader.timeRange = CMTimeRange(
        start: CMTime(value: startUs, timescale: 1_000_000), duration: .positiveInfinity)
    }
    guard reader.startReading() else {
      throw ExtractError(
        "unsupported", "AVFoundation cannot decode this sound: \(String(describing: reader.error))")
    }
  }

  func read(frames: Int) throws -> (position: Int64, samples: [Float])? {
    while !ended && pending.count < frames * channels {
      guard let sample = output.copyNextSampleBuffer() else {
        ended = true
        if reader.status == .failed {
          throw ExtractError(
            "failed", "reading the sound failed: \(String(describing: reader.error))")
        }
        break
      }
      guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
      let length = CMBlockBufferGetDataLength(block)
      if length == 0 { continue }
      let time = CMSampleBufferGetPresentationTimeStamp(sample)
      let position = Int64((CMTimeGetSeconds(time) * Double(rate)).rounded())
      var samples = [Float](repeating: 0, count: length / 4)
      samples.withUnsafeMutableBytes { pointer in
        _ = CMBlockBufferCopyDataBytes(
          block, atOffset: 0, dataLength: length, destination: pointer.baseAddress!)
      }
      if pending.isEmpty {
        pendingPosition = position
        pending = samples
      } else {
        // The next block follows where the pending ones end; one that starts
        // elsewhere is handed on as its own block next time.
        let expected = pendingPosition + Int64(pending.count / channels)
        if abs(position - expected) > 1 {
          let block = (pendingPosition, pending)
          pendingPosition = position
          pending = samples
          return block
        }
        pending.append(contentsOf: samples)
      }
    }
    if pending.isEmpty { return nil }
    let block = (pendingPosition, pending)
    pending = []
    return block
  }

  func close() {
    if reader.status == .reading { reader.cancelReading() }
  }
}

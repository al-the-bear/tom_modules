import AVFoundation
import ImageIO
import Speech

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

private struct ExtractError: Error, CustomStringConvertible {
  let description: String
  init(_ text: String) { description = text }
}

/// Audio and still frames out of a video with AVFoundation: `AVAssetReader`
/// decodes the sound to PCM at the rate and channel count asked for,
/// `AVAssetImageGenerator` returns a frame at a time.
public class TomMediaExtractProbePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(
      name: "tom_media_probe/extract", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(TomMediaExtractProbePlugin(), channel: channel)
  }

  private let queue = DispatchQueue(label: "tom_media_probe.extract", qos: .userInitiated)

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    guard let path = args["path"] as? String else {
      result(FlutterError(code: "arguments", message: "path is missing", details: nil))
      return
    }
    let url = path.hasPrefix("file:") ? URL(string: path)! : URL(fileURLWithPath: path)
    if call.method == "transcribe" {
      transcribe(url, locale: args["locale"] as? String ?? "en-US", result: result)
      return
    }
    let rate = args["sampleRate"] as? Int ?? 16000
    let channels = args["channels"] as? Int ?? 1
    queue.async {
      do {
        let value: Any
        switch call.method {
        case "info":
          value = try self.info(url)
        case "audioToWav":
          value = try self.audioToWav(
            url, out: args["out"] as? String ?? "", rate: rate, channels: channels)
        case "audioPcm":
          var data = Data()
          _ = try self.readAudio(
            url, rate: rate, channels: channels, startMs: args["startMs"] as? Int ?? 0,
            durationMs: args["durationMs"] as? Int
          ) { data.append($0) }
          value = FlutterStandardTypedData(bytes: data)
        case "frame":
          value = try self.frame(
            url, timeMs: args["timeMs"] as? Int ?? 0, maxWidth: args["maxWidth"] as? Int ?? 0,
            exact: args["exact"] as? Bool ?? true)
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
          return
        }
        DispatchQueue.main.async { result(value) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "extract", message: "\(error)", details: nil))
        }
      }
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
      throw ExtractError("AVFoundation finds no audio or video track in this file")
    }
    var out: [String: Any] = [
      "durationMs": Int(CMTimeGetSeconds(asset.duration) * 1000),
      "hasVideo": video != nil,
      "hasAudio": audio != nil,
    ]
    if let video = video {
      let size = video.naturalSize.applying(video.preferredTransform)
      out["width"] = Int(abs(size.width))
      out["height"] = Int(abs(size.height))
      out["fps"] = Double(video.nominalFrameRate)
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

  /// A range of a sound file through AVAudioFile, which seeks to the exact
  /// sample: AVAssetReader loses part of a FLAC range that does not start at
  /// 0 s (a 12 s range came back as 9.5 s). Nil when AVAudioFile cannot open
  /// the file (a video), which then goes through AVAssetReader.
  private func readAudioFileRange(
    _ url: URL, rate: Int, channels: Int, startMs: Int, durationMs: Int?,
    sink: (Data) throws -> Void
  ) throws -> Int? {
    guard let file = try? AVAudioFile(forReading: url) else { return nil }
    let source = file.processingFormat
    let start = AVAudioFramePosition(Double(startMs) / 1000 * source.sampleRate)
    if start >= file.length { return 0 }
    file.framePosition = start
    var remaining = file.length - start
    if let durationMs = durationMs {
      remaining = min(remaining, AVAudioFramePosition(Double(durationMs) / 1000 * source.sampleRate))
    }
    guard
      let target = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: Double(rate),
        channels: AVAudioChannelCount(channels), interleaved: true),
      let converter = AVAudioConverter(from: source, to: target)
    else { return nil }
    if source.channelCount > AVAudioChannelCount(channels) {
      converter.downmix = true
    }
    let block: AVAudioFrameCount = 8192
    let capacity = AVAudioFrameCount(Double(block) * Double(rate) / source.sampleRate) + 1024
    var ended = false
    var bytes = 0
    while true {
      guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { break }
      var failure: NSError?
      let status = converter.convert(to: out, error: &failure) { _, inputStatus in
        if ended || remaining <= 0 {
          ended = true
          inputStatus.pointee = .endOfStream
          return nil
        }
        let count = AVAudioFrameCount(min(AVAudioFramePosition(block), remaining))
        guard let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: count),
          (try? file.read(into: input, frameCount: count)) != nil, input.frameLength > 0
        else {
          ended = true
          inputStatus.pointee = .endOfStream
          return nil
        }
        remaining -= AVAudioFramePosition(input.frameLength)
        inputStatus.pointee = .haveData
        return input
      }
      if let failure = failure { throw failure }
      if out.frameLength > 0, let samples = out.int16ChannelData {
        let length = Int(out.frameLength) * channels * 2
        try sink(Data(bytes: samples[0], count: length))
        bytes += length
      }
      if status == .endOfStream || status == .error { break }
    }
    return bytes
  }

  /// Decodes the sound and hands every block of 16-bit samples to `sink`.
  private func readAudio(
    _ url: URL, rate: Int, channels: Int, startMs: Int, durationMs: Int?,
    sink: (Data) throws -> Void
  ) throws -> Int {
    if startMs > 0 || durationMs != nil,
      let bytes = try readAudioFileRange(
        url, rate: rate, channels: channels, startMs: startMs, durationMs: durationMs, sink: sink)
    {
      return bytes
    }
    let asset = AVURLAsset(url: url)
    guard let track = asset.tracks(withMediaType: .audio).first else {
      throw ExtractError("the file has no audio track AVFoundation can read")
    }
    let reader = try AVAssetReader(asset: asset)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: rate,
      AVNumberOfChannelsKey: channels,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    reader.add(output)
    // Only the start goes into the time range: with a duration as well,
    // AVFoundation ends a FLAC range that does not start at 0 seconds early
    // (a 12 s range came back as 9.5 s, another as nothing). The range's
    // length is counted out here instead.
    if startMs > 0 {
      reader.timeRange = CMTimeRange(
        start: CMTime(value: Int64(startMs), timescale: 1000), duration: CMTime.positiveInfinity)
    }
    let wanted: Int? = durationMs.map { Int((Int64($0) * Int64(rate) / 1000)) * channels * 2 }
    guard reader.startReading() else {
      throw reader.error ?? ExtractError("the reader does not start")
    }
    var bytes = 0
    while let sample = output.copyNextSampleBuffer() {
      guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
      var length = CMBlockBufferGetDataLength(block)
      if let wanted = wanted {
        length = min(length, wanted - bytes)
      }
      var data = Data(count: length)
      data.withUnsafeMutableBytes { pointer in
        _ = CMBlockBufferCopyDataBytes(
          block, atOffset: 0, dataLength: length, destination: pointer.baseAddress!)
      }
      try sink(data)
      bytes += length
      if let wanted = wanted, bytes >= wanted {
        reader.cancelReading()
        return bytes
      }
    }
    if reader.status == .failed {
      throw reader.error ?? ExtractError("reading the audio failed")
    }
    return bytes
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

  private func audioToWav(_ url: URL, out: String, rate: Int, channels: Int) throws -> [String: Any]
  {
    FileManager.default.createFile(atPath: out, contents: nil)
    guard let file = FileHandle(forWritingAtPath: out) else {
      throw ExtractError("cannot write \(out)")
    }
    defer { file.closeFile() }
    file.write(wavHeader(dataBytes: 0, rate: rate, channels: channels))
    let bytes = try readAudio(url, rate: rate, channels: channels, startMs: 0, durationMs: nil) {
      file.write($0)
    }
    file.seek(toFileOffset: 0)
    file.write(wavHeader(dataBytes: bytes, rate: rate, channels: channels))
    return ["frames": bytes / (2 * channels), "sampleRate": rate, "channels": channels]
  }

  private func frame(_ url: URL, timeMs: Int, maxWidth: Int, exact: Bool) throws -> [String: Any] {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    if maxWidth > 0 {
      generator.maximumSize = CGSize(width: maxWidth, height: maxWidth * 8)
    }
    if exact {
      generator.requestedTimeToleranceBefore = .zero
      generator.requestedTimeToleranceAfter = .zero
    }
    var actual = CMTime.zero
    let image = try generator.copyCGImage(
      at: CMTime(value: Int64(timeMs), timescale: 1000), actualTime: &actual)
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, "public.jpeg" as CFString, 1, nil)
    else {
      throw ExtractError("no JPEG encoder")
    }
    CGImageDestinationAddImage(
      destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw ExtractError("the JPEG could not be written")
    }
    return [
      "jpeg": FlutterStandardTypedData(bytes: data as Data),
      "timeMs": Int((CMTimeGetSeconds(actual) * 1000).rounded()),
      "width": image.width,
      "height": image.height,
    ]
  }

  /// The platform's own recognizer (Speech framework) over a file, on the
  /// device when it can be. Answers `text`, `onDevice`, and `words` with
  /// their times and confidence.
  private func transcribe(_ url: URL, locale: String, result: @escaping FlutterResult) {
    SFSpeechRecognizer.requestAuthorization { status in
      guard status == .authorized else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "permission",
              message: "speech recognition is not allowed (status \(status.rawValue))",
              details: nil))
        }
        return
      }
      DispatchQueue.main.async {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)) else {
          result(
            FlutterError(code: "locale", message: "no recognizer for \(locale)", details: nil))
          return
        }
        guard recognizer.isAvailable else {
          result(
            FlutterError(
              code: "unavailable", message: "the recognizer for \(locale) is not available",
              details: nil))
          return
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        let onDevice = recognizer.supportsOnDeviceRecognition
        request.requiresOnDeviceRecognition = onDevice
        if #available(iOS 16.0, macOS 13.0, *) {
          request.addsPunctuation = true
        }
        let collector = RecognitionCollector(onDevice: onDevice, result: result)
        activeCollectors.append(collector)
        collector.task = recognizer.recognitionTask(with: request, delegate: collector)
      }
    }
  }
}

/// The collectors of tasks still running: the task does not keep its
/// delegate alive.
private var activeCollectors: [RecognitionCollector] = []

/// Collects every utterance of a file: the recognizer finishes one
/// transcription per stretch of speech and the whole task at the end.
private class RecognitionCollector: NSObject, SFSpeechRecognitionTaskDelegate {
  init(onDevice: Bool, result: @escaping FlutterResult) {
    self.onDevice = onDevice
    self.result = result
  }

  let onDevice: Bool
  let result: FlutterResult
  var task: SFSpeechRecognitionTask?
  private var texts: [String] = []
  private var words: [[String: Any]] = []
  private var answered = false

  func speechRecognitionTask(
    _ task: SFSpeechRecognitionTask, didFinishRecognition recognitionResult: SFSpeechRecognitionResult
  ) {
    texts.append(recognitionResult.bestTranscription.formattedString)
    for segment in recognitionResult.bestTranscription.segments {
      words.append([
        "text": segment.substring, "start": segment.timestamp,
        "end": segment.timestamp + segment.duration, "confidence": Double(segment.confidence),
      ])
    }
  }

  func speechRecognitionTask(
    _ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool
  ) {
    if answered { return }
    answered = true
    let error = task.error
    DispatchQueue.main.async {
      if !successfully && self.texts.isEmpty {
        self.result(
          FlutterError(
            code: "recognition", message: "\(String(describing: error))", details: nil))
      } else {
        self.result([
          "text": self.texts.joined(separator: " "), "onDevice": self.onDevice,
          "utterances": self.texts.count, "words": self.words,
        ])
      }
      self.task = nil
      activeCollectors.removeAll { $0 === self }
    }
  }
}

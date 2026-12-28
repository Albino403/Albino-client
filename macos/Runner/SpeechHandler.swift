import AVFoundation
import FlutterMacOS

/// Reads one Korean text at a time, with the natural voice when its model is
/// loaded and otherwise with a voice installed in macOS.
final class SpeechHandler: NSObject, NativeHandler, AVSpeechSynthesizerDelegate {
  private static let maxTextLength = 1000
  /// An output device that works begins to play long before this.
  private static let startTimeout: TimeInterval = 5

  private let naturalVoice: NaturalVoice
  /// The rate of the latest text, for when the macOS voice has to take over.
  private var rate = 0
  private var synthesizer: AVSpeechSynthesizer?
  /// The text being read, until macOS reports its end.
  private var current: AVSpeechUtterance?
  /// When reading was requested, until macOS reports its start.
  private var requested: TimeInterval?

  init(naturalVoice: NaturalVoice = NaturalVoice()) {
    self.naturalVoice = naturalVoice
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "speech.load":
      guard let folder = call.map["modelFolder"] as? String, !folder.isEmpty else {
        return result(Self.error("invalid_speech_model", "Expected a model folder."))
      }
      naturalVoice.load(folder)
      result(nil)
    case "speech.release":
      naturalVoice.release()
      result(nil)
    case "speech.speak", "speech.prepare":
      guard let text = call.map["text"] as? String, !text.isEmpty,
        text.utf16.count <= Self.maxTextLength
      else { return result(Self.error("invalid_speech_text", "Expected a short text.")) }
      guard let rate = call.map["rate"] as? Int, (-10...10).contains(rate) else {
        return result(Self.error("invalid_speech_rate", "Expected a rate of -10 to 10."))
      }
      guard call.method == "speech.speak" else {
        naturalVoice.prepare(text, rate: rate)
        return result(nil)
      }
      self.rate = rate
      stopSystemVoice()
      if !naturalVoice.speak(text, rate: rate) && !speak(text, rate: rate) {
        return result(Self.voiceMissing)
      }
      result(nil)
    case "speech.stop":
      naturalVoice.stop()
      stopSystemVoice()
      result(nil)
    case "speech.isSpeaking":
      switch naturalVoice.update() {
      case .speaking:
        return result(true)
      case .failed(let unread) where !unread.isEmpty:
        if !speak(unread, rate: rate) { return result(Self.voiceMissing) }
      case .failed, .idle:
        break
      }
      guard current != nil else { return result(false) }
      guard let requested,
        ProcessInfo.processInfo.systemUptime - requested > Self.startTimeout
      else { return result(true) }
      stopSystemVoice()
      // A new synthesizer picks up a changed output device.
      synthesizer = nil
      result(Self.error("speech_failed", "macOS speech failed."))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    naturalVoice.release()
    stopSystemVoice()
  }

  private func stopSystemVoice() {
    current = nil
    requested = nil
    synthesizer?.stopSpeaking(at: .immediate)
  }

  /// Replaces what is being read. Returns false without a Korean voice.
  private func speak(_ text: String, rate: Int) -> Bool {
    stopSystemVoice()
    guard let voice = Self.koreanVoice() else { return false }
    let synthesizer = self.synthesizer ?? AVSpeechSynthesizer()
    synthesizer.delegate = self
    self.synthesizer = synthesizer
    // Plain text, so screen text is never interpreted as speech markup.
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = voice
    utterance.rate = Self.speed(for: rate)
    current = utterance
    requested = ProcessInfo.processInfo.systemUptime
    synthesizer.speak(utterance)
    return true
  }

  /// A better voice that the user added wins over the preinstalled one.
  private static func koreanVoice() -> AVSpeechSynthesisVoice? {
    let preset = AVSpeechSynthesisVoice(language: "ko-KR")
    let best = AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language == "ko-KR" }
      .max { $0.quality.rawValue < $1.quality.rawValue }
    guard let preset else { return best }
    guard let best, best.quality.rawValue > preset.quality.rawValue else { return preset }
    return best
  }

  /// The macOS speed that sounds like a Windows rate from -10 to 10. Measured
  /// with the preinstalled voice.
  static func speed(for rate: Int) -> Float {
    let normal = AVSpeechUtteranceDefaultSpeechRate
    return max(0, normal + Float(rate) * (rate < 0 ? 0.05 : 0.028))
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { if self.current === utterance { self.requested = nil } }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { if self.current === utterance { self.current = nil } }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { if self.current === utterance { self.current = nil } }
  }

  private static var voiceMissing: FlutterError {
    error("speech_voice_missing", "No Korean voice is installed.")
  }

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }
}

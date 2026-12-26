import FlutterMacOS
import XCTest

@testable import albino_client

final class AudioTests: HandlerTestCase {
  private func samples(_ data: Data) -> [Int16] {
    data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
  }

  func testConvertsAndLimitsSound() {
    let session = AudioSession()
    [0, 1, -1, 2, 0.5].withUnsafeBufferPointer { session.append($0) }
    XCTAssertEqual(samples(session.read()), [0, 32767, -32767, 32767, 16384])

    let long = (0..<20000).map { Float($0) / 32767 }
    long.withUnsafeBufferPointer { session.append($0) }
    let kept = samples(session.read())
    XCTAssertEqual(kept.count, 16000)
    XCTAssertEqual(kept.last, 19999)
  }

  func testFillsSilenceWhileNothingPlays() {
    let session = AudioSession()
    let start = ProcessInfo.processInfo.systemUptime + 10
    XCTAssertEqual(session.read(now: start).count, 32000)
    XCTAssertEqual(session.read(now: start + 0.25).count, 8000)
    XCTAssertEqual(session.read(now: start + 0.25).count, 0)
  }

  func testReportsReadingBeforeStart() {
    let handler = AudioHandler()
    XCTAssertEqual(errorCode(handler, "audio.read"), "audio_not_started")
    XCTAssertNil(call(handler, "audio.stop"))
  }

  // Never plays a sound, because tests also run on the computers of the team.
  func testRejectsInvalidSpeech() {
    let handler = SpeechHandler()
    XCTAssertEqual(
      errorCode(handler, "speech.load", ["modelFolder": ""]), "invalid_speech_model")
    XCTAssertEqual(
      errorCode(handler, "speech.speak", ["text": "", "rate": 0] as [String: Any]),
      "invalid_speech_text")
    XCTAssertEqual(
      errorCode(
        handler, "speech.speak",
        ["text": String(repeating: "가", count: 1001), "rate": 0] as [String: Any]),
      "invalid_speech_text")
    XCTAssertEqual(
      errorCode(handler, "speech.speak", ["text": "글", "rate": 11] as [String: Any]),
      "invalid_speech_rate")
    XCTAssertEqual(call(handler, "speech.isSpeaking") as? Bool, false)
    XCTAssertNil(call(handler, "speech.stop"))
  }

  func testSpeechSpeedGrowsWithTheRate() {
    let speeds = (-10...10).map(SpeechHandler.speed)
    XCTAssertEqual(speeds, speeds.sorted())
    XCTAssertEqual(speeds[10], 0.5)
    XCTAssertTrue(speeds.allSatisfy { (0...1).contains($0) })
  }
}

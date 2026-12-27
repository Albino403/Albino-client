import XCTest

@testable import albino_client

/// Creates one second of sound for every text, except for the ones that fail.
private final class FakeCreator: SpeechCreator {
  let sampleRate: Double = 100
  var failing = ""
  private(set) var created: [String] = []

  func synthesize(_ text: String, speed: Float, isCancelled: @escaping () -> Bool) -> Data? {
    created.append(text)
    return text == failing ? nil : Data(count: 400)
  }
}

private final class FakePlayer: SpeechPlayer {
  var works = true
  private(set) var pending: [() -> Void] = []

  func play(_ samples: Data, sampleRate: Double, finished: @escaping () -> Void) -> Bool {
    if works { pending.append(finished) }
    return works
  }

  func finishNext() { pending.removeFirst()() }
  func stop() { pending = [] }
  func close() { pending = [] }
}

final class NaturalVoiceTests: XCTestCase {
  private let creator = FakeCreator()
  private let player = FakePlayer()
  private lazy var voice = NaturalVoice(player: player) { [creator] in
    $0 == "missing" ? nil : creator
  }

  private func wait(_ condition: () -> Bool, line: UInt = #line) {
    let deadline = Date().addingTimeInterval(5)
    var met = condition()
    while !met && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.01))
      met = condition()
    }
    XCTAssertTrue(met, line: line)
  }

  func testRuntimeLoadsFromTheApp() {
    XCTAssertTrue(SpeechSynthesizer.isRuntimeAvailable)
    XCTAssertNil(SpeechSynthesizer(modelFolder: NSTemporaryDirectory()))
  }

  func testSplitsAtSentenceEnds() {
    let sentence = String(repeating: "가", count: 70) + ". "
    XCTAssertEqual(SpeechSynthesizer.split("안녕. 반가워!"), ["안녕. 반가워!"])
    XCTAssertEqual(SpeechSynthesizer.split(sentence + sentence), [sentence, sentence])
    let words = String(repeating: "단어 ", count: 100)
    let parts = SpeechSynthesizer.split(words)
    XCTAssertEqual(parts.joined(), words)
    XCTAssertTrue(parts.allSatisfy { $0.utf16.count <= 120 && $0.hasSuffix(" ") })
    let faces = String(repeating: "a", count: 119) + String(repeating: "😀", count: 80)
    XCTAssertEqual(SpeechSynthesizer.split(faces).joined(), faces)
  }

  func testCleansScreenText() {
    XCTAssertEqual(
      SpeechSynthesizer.clean("  Hi <laugh>  there , a@b “ok” ★"),
      "Hi laugh there, a at b \"ok\"")
    // Korean syllables become separate letters, as the model expects.
    XCTAssertEqual(SpeechSynthesizer.clean("가").unicodeScalars.map(\.value), [0x1100, 0x1161])
    XCTAssertEqual(SpeechSynthesizer.clean("😀"), "")
  }

  func testReadsPartsInOrderAndUsesPreparedSpeech() {
    XCTAssertFalse(voice.speak("먼저", rate: 0))
    voice.load("model")
    XCTAssertTrue(voice.speak("하나", rate: 0))
    voice.prepare("둘", rate: 0)
    XCTAssertEqual(voice.update(), .speaking)
    wait { creator.created == ["하나", "둘"] && player.pending.count == 1 }
    player.finishNext()
    XCTAssertEqual(voice.update(), .idle)
    XCTAssertTrue(voice.speak("둘", rate: 0))
    wait { player.pending.count == 1 }
    XCTAssertEqual(creator.created, ["하나", "둘"])
    voice.stop()
    XCTAssertEqual(voice.update(), .idle)
  }

  func testReturnsWhatWasNotRead() {
    let first = String(repeating: "가", count: 70) + ". "
    let second = String(repeating: "나", count: 70)
    creator.failing = second
    voice.load("model")
    XCTAssertTrue(voice.speak(first + second, rate: 0))
    wait { creator.created.count == 2 && player.pending.count == 1 }
    XCTAssertEqual(voice.update(), .speaking)
    player.finishNext()
    wait { voice.update() == .failed(unread: second) }
  }

  func testFailsWithoutModelOrOutput() {
    voice.load("missing")
    if voice.speak("글", rate: 0) { wait { voice.update() == .failed(unread: "글") } }
    XCTAssertFalse(voice.speak("글", rate: 0))

    player.works = false
    voice.load("model")
    XCTAssertTrue(voice.speak("글", rate: 0))
    wait { voice.update() == .failed(unread: "글") }

    // A removed device accepts the sound but never reports its end.
    player.works = true
    XCTAssertTrue(voice.speak("글", rate: 0))
    wait { player.pending.count == 1 }
    let later = ProcessInfo.processInfo.systemUptime + 60
    XCTAssertEqual(voice.update(now: later), .failed(unread: "글"))
    voice.release()
    XCTAssertFalse(voice.speak("글", rate: 0))
  }
}

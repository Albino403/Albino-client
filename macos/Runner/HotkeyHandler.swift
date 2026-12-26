import Carbon.HIToolbox
import FlutterMacOS

/// Shortcuts that work while another program is used.
final class HotkeyHandler: NativeHandler {
  private struct Binding {
    var command: String
    var key: UInt32
    var modifiers: UInt32
  }

  private static let commands: Set = ["pauseToggle", "original", "visibility", "stop"]
  private static let signature: OSType = 0x414C_424E  // "ALBN"

  /// Dart names keys by their Windows virtual-key code, which equals the ASCII
  /// code for letters and digits.
  private static let keys: [Int: Int] = {
    let letters = [
      kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
      kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
      kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
      kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
    ]
    let digits = [
      kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
      kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]
    var keys: [Int: Int] = [:]
    for (index, key) in letters.enumerated() { keys[0x41 + index] = key }
    for (index, key) in digits.enumerated() { keys[0x30 + index] = key }
    return keys
  }()

  /// Windows modifier flags and the keys at their place on a Mac.
  private static let modifiers = [
    1: optionKey, 2: controlKey, 4: shiftKey, 8: cmdKey,
  ]

  private let send: (String) -> Void
  private var eventHandler: EventHandlerRef?
  private var registered: [EventHotKeyRef] = []
  private var bindings: [Binding] = []

  /// `send` receives the command of a pressed shortcut.
  init(send: @escaping (String) -> Void) {
    self.send = send
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "hotkey.register":
      guard let bindings = Self.read(call.arguments), register(bindings) else {
        result(
          FlutterError(
            code: "hotkey_registration_failed", message: "Invalid or unavailable shortcuts.",
            details: nil))
        return
      }
      result(nil)
    case "hotkey.unregister":
      close()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    registered.forEach { UnregisterEventHotKey($0) }
    registered = []
    bindings = []
    if let eventHandler { RemoveEventHandler(eventHandler) }
    eventHandler = nil
  }

  /// Every command needs exactly one shortcut with a modifier.
  private static func read(_ value: Any?) -> [Binding]? {
    guard let list = value as? [[String: Any]], list.count == commands.count else { return nil }
    let bindings = list.compactMap { map -> Binding? in
      guard let command = map["command"] as? String, commands.contains(command),
        let key = (map["key"] as? Int).flatMap({ keys[$0] }),
        let flags = map["modifiers"] as? Int, flags > 0, flags < 16
      else { return nil }
      let mask = modifiers.reduce(0) { flags & $1.key != 0 ? $0 | $1.value : $0 }
      return Binding(command: command, key: UInt32(key), modifiers: UInt32(mask))
    }
    return Set(bindings.map(\.command)) == commands ? bindings : nil
  }

  private func register(_ next: [Binding]) -> Bool {
    close()
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let context = Unmanaged.passUnretained(self).toOpaque()
    let installed = InstallEventHandler(
      GetEventDispatcherTarget(),
      { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        return Unmanaged<HotkeyHandler>.fromOpaque(context).takeUnretainedValue().pressed(event)
      }, 1, &type, context, &eventHandler)
    guard installed == noErr else { return false }
    bindings = next
    for (index, binding) in next.enumerated() {
      var hotkey: EventHotKeyRef?
      // Exclusive, so that a shortcut of another program is reported.
      let status = RegisterEventHotKey(
        binding.key, binding.modifiers,
        EventHotKeyID(signature: Self.signature, id: UInt32(index)), GetEventDispatcherTarget(),
        OptionBits(kEventHotKeyExclusive), &hotkey)
      guard status == noErr, let hotkey else {
        close()
        return false
      }
      registered.append(hotkey)
    }
    return true
  }

  private func pressed(_ event: EventRef) -> OSStatus {
    var id = EventHotKeyID()
    let status = GetEventParameter(
      event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
      MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, id.signature == Self.signature, bindings.indices.contains(Int(id.id))
    else { return OSStatus(eventNotHandledErr) }
    send(bindings[Int(id.id)].command)
    return noErr
  }
}

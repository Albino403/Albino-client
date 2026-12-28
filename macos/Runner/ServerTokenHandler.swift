import FlutterMacOS
import Foundation
import Security

/// Keeps the access token of each server in the login keychain.
///
/// Tokens never appear in logs or error messages.
final class ServerTokenHandler: NativeHandler {
  private static let maxLength = 512

  private let service: String
  // The keychain may ask the user and must not block the app meanwhile.
  private let queue = DispatchQueue(label: "albino.serverToken")

  init(service: String = "Albino/AppToken") {
    self.service = service
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let action: (String) -> Any?
    switch call.method {
    case "serverToken.read":
      action = read
    case "serverToken.write":
      guard let token = Self.text(call.map["token"]) else {
        result(FlutterError(code: "invalid_arguments", message: "Expected a token.", details: nil))
        return
      }
      action = { self.write(token, for: $0) }
    case "serverToken.delete":
      action = delete
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    // One item per server, so that a token is never sent to another one.
    guard let server = Self.text(call.map["server"]) else {
      result(
        FlutterError(
          code: "invalid_arguments", message: "Expected a server address.", details: nil))
      return
    }
    queue.async {
      let answer = action(server)
      DispatchQueue.main.async { result(answer) }
    }
  }

  func close() {}

  private static func text(_ value: Any?) -> String? {
    guard let text = value as? String, !text.isEmpty, text.utf8.count <= maxLength else {
      return nil
    }
    return text
  }

  private func item(for server: String) -> [CFString: Any] {
    [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: server,
    ]
  }

  private func read(_ server: String) -> Any? {
    var query = item(for: server)
    query[kSecReturnData] = true
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = found as? Data else { return Self.failure(status) }
    return String(data: data, encoding: .utf8)
  }

  private func write(_ token: String, for server: String) -> Any? {
    let data = Data(token.utf8)
    var status = SecItemUpdate(
      item(for: server) as CFDictionary, [kSecValueData: data] as CFDictionary)
    if status == errSecItemNotFound {
      var new = item(for: server)
      new[kSecValueData] = data
      status = SecItemAdd(new as CFDictionary, nil)
    }
    return status == errSecSuccess ? nil : Self.failure(status)
  }

  private func delete(_ server: String) -> Any? {
    let status = SecItemDelete(item(for: server) as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound ? nil : Self.failure(status)
  }

  private static func failure(_ status: OSStatus) -> FlutterError {
    FlutterError(
      code: "server_token_failed", message: "The macOS keychain failed.", details: Int(status))
  }
}

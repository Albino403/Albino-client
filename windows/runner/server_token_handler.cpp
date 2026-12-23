#include "server_token_handler.h"

#include <Windows.h>
#include <wincred.h>

#include <cstdint>
#include <string>

namespace server_token_handler {
namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr char kReadMethod[] = "serverToken.read";
constexpr char kWriteMethod[] = "serverToken.write";
constexpr char kDeleteMethod[] = "serverToken.delete";
constexpr size_t kMaxServerLength = 512;
constexpr size_t kMaxTokenLength = 512;

const std::string* FindString(const EncodableValue* arguments,
                              const char* key) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  if (map == nullptr) {
    return nullptr;
  }
  const auto entry = map->find(EncodableValue(key));
  return entry == map->end() ? nullptr
                             : std::get_if<std::string>(&entry->second);
}

// One credential per server, so that a token is never sent to another one.
std::wstring CredentialName(const std::string* server) {
  if (server == nullptr || server->empty() ||
      server->size() > kMaxServerLength) {
    return {};
  }
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                       server->data(),
                                       static_cast<int>(server->size()),
                                       nullptr, 0);
  if (size <= 0) {
    return {};
  }
  std::wstring name(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, server->data(),
                      static_cast<int>(server->size()), name.data(), size);
  return L"Albino/AppToken/" + name;
}

void Fail(flutter::MethodResult<EncodableValue>* result, DWORD error) {
  result->Error("server_token_failed", "Windows Credential Manager failed.",
                EncodableValue(static_cast<std::int64_t>(error)));
}

}  // namespace

void HandleMethodCall(const flutter::MethodCall<EncodableValue>& method_call,
                      flutter::MethodResult<EncodableValue>* result) {
  const auto& method = method_call.method_name();
  if (method != kReadMethod && method != kWriteMethod &&
      method != kDeleteMethod) {
    result->NotImplemented();
    return;
  }
  std::wstring name =
      CredentialName(FindString(method_call.arguments(), "server"));
  if (name.empty()) {
    result->Error("invalid_arguments", "Expected a server address.");
    return;
  }

  if (method == kReadMethod) {
    CREDENTIALW* credential = nullptr;
    if (!CredReadW(name.c_str(), CRED_TYPE_GENERIC, 0, &credential)) {
      const DWORD error = GetLastError();
      if (error == ERROR_NOT_FOUND) {
        result->Success();
      } else {
        Fail(result, error);
      }
      return;
    }
    const std::string token(
        reinterpret_cast<const char*>(credential->CredentialBlob),
        credential->CredentialBlobSize);
    CredFree(credential);
    result->Success(EncodableValue(token));
    return;
  }

  if (method == kWriteMethod) {
    const auto* token = FindString(method_call.arguments(), "token");
    if (token == nullptr || token->empty() ||
        token->size() > kMaxTokenLength) {
      result->Error("invalid_arguments", "Expected a token.");
      return;
    }
    std::string blob = *token;
    CREDENTIALW credential{};
    credential.Type = CRED_TYPE_GENERIC;
    credential.TargetName = name.data();
    credential.CredentialBlobSize = static_cast<DWORD>(blob.size());
    credential.CredentialBlob = reinterpret_cast<BYTE*>(blob.data());
    credential.Persist = CRED_PERSIST_LOCAL_MACHINE;
    if (!CredWriteW(&credential, 0)) {
      Fail(result, GetLastError());
      return;
    }
    result->Success();
    return;
  }

  if (!CredDeleteW(name.c_str(), CRED_TYPE_GENERIC, 0)) {
    const DWORD error = GetLastError();
    if (error != ERROR_NOT_FOUND) {
      Fail(result, error);
      return;
    }
  }
  result->Success();
}

}  // namespace server_token_handler

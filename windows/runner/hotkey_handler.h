#ifndef RUNNER_HOTKEY_HANDLER_H_
#define RUNNER_HOTKEY_HANDLER_H_

#include <windows.h>
#include <flutter/encodable_value.h>

#include <string>
#include <vector>

class HotkeyHandler {
 public:
  explicit HotkeyHandler(HWND owner) : owner_(owner) {}
  ~HotkeyHandler();
  bool Register(const flutter::EncodableValue* bindings);
  void Unregister();
  const char* Command(WPARAM id) const;

 private:
  HWND owner_;
  std::vector<int> registered_;
};

#endif  // RUNNER_HOTKEY_HANDLER_H_

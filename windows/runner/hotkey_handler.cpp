#include "hotkey_handler.h"

#include <algorithm>
#include <array>

namespace {
using Value = flutter::EncodableValue;
constexpr int kFirstId = 0xA100;
constexpr std::array<const char*, 4> kCommands = {
    "pauseToggle", "original", "visibility", "stop"};

const Value* Get(const Value& value, const char* key) {
  const auto* map = std::get_if<flutter::EncodableMap>(&value);
  if (!map) return nullptr;
  const auto it = map->find(Value(std::string(key)));
  return it == map->end() ? nullptr : &it->second;
}
}  // namespace

HotkeyHandler::~HotkeyHandler() { Unregister(); }

bool HotkeyHandler::Register(const Value* bindings) {
  const auto* list = bindings ? std::get_if<flutter::EncodableList>(bindings) : nullptr;
  if (!list || list->size() != kCommands.size()) return false;
  std::array<int, 4> keys{}, modifiers{};
  for (const auto& binding : *list) {
    const auto* command_value = Get(binding, "command");
    const auto* command = command_value ? std::get_if<std::string>(command_value) : nullptr;
    const auto* key_value = Get(binding, "key");
    const auto* key = key_value ? std::get_if<int32_t>(key_value) : nullptr;
    const auto* mod_value = Get(binding, "modifiers");
    const auto* mod = mod_value ? std::get_if<int32_t>(mod_value) : nullptr;
    if (!command || !key || !mod || *key < 1 || *key > 254 ||
        *mod <= 0 || (*mod & ~(MOD_ALT | MOD_CONTROL | MOD_SHIFT | MOD_WIN))) return false;
    const auto it = std::find(kCommands.begin(), kCommands.end(), *command);
    if (it == kCommands.end()) return false;
    const auto index = static_cast<size_t>(it - kCommands.begin());
    if (keys[index]) return false;
    keys[index] = *key;
    modifiers[index] = *mod;
  }
  Unregister();
  for (size_t i = 0; i < keys.size(); ++i) {
    const int id = kFirstId + static_cast<int>(i);
    if (!RegisterHotKey(owner_, id, modifiers[i] | MOD_NOREPEAT, keys[i])) {
      Unregister();
      return false;
    }
    registered_.push_back(id);
  }
  return true;
}

void HotkeyHandler::Unregister() {
  for (const int id : registered_) UnregisterHotKey(owner_, id);
  registered_.clear();
}

const char* HotkeyHandler::Command(WPARAM id) const {
  if (id < kFirstId || id >= kFirstId + kCommands.size() || registered_.empty()) return nullptr;
  return kCommands[id - kFirstId];
}

#include "overlay_renderer.h"

#include <algorithm>
#include <cmath>
#include <limits>
#include <utility>

namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;

const Value* Get(const Value* value, const char* key) {
  if (!value) return nullptr;
  const auto* map = std::get_if<Map>(value);
  if (!map) return nullptr;
  const auto it = map->find(Value(std::string(key)));
  return it == map->end() ? nullptr : &it->second;
}

bool Number(const Value* value, double* result) {
  if (!value) return false;
  if (const auto* decimal = std::get_if<double>(value)) *result = *decimal;
  else if (const auto* int32_value = std::get_if<int32_t>(value)) *result = *int32_value;
  else if (const auto* int64_value = std::get_if<int64_t>(value)) *result = static_cast<double>(*int64_value);
  else return false;
  return std::isfinite(*result);
}

bool Integer(const Value* value, int64_t* result) {
  if (!value) return false;
  if (const auto* int32_value = std::get_if<int32_t>(value)) *result = *int32_value;
  else if (const auto* int64_value = std::get_if<int64_t>(value)) *result = *int64_value;
  else return false;
  return true;
}

std::wstring WideText(const Value* value) {
  const auto* text = value ? std::get_if<std::string>(value) : nullptr;
  if (!text || text->empty() || text->size() > 4096) return {};
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
      text->data(), static_cast<int>(text->size()), nullptr, 0);
  if (!size) return {};
  std::wstring result(size, L'\0');
  if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text->data(),
      static_cast<int>(text->size()), result.data(), size)) return {};
  return result;
}
}  // namespace

OverlayRenderer::Update OverlayRenderer::SetFrame(const Value* value) {
  int64_t id = -1, width = 0, height = 0;
  const auto* info = Get(value, "captureInfo");
  const auto* items_value = Get(value, "items");
  const auto* items = items_value ? std::get_if<flutter::EncodableList>(items_value) : nullptr;
  if (!Integer(Get(value, "frameId"), &id) || id < 0 ||
      !Integer(Get(info, "width"), &width) || width <= 0 ||
      !Integer(Get(info, "height"), &height) || height <= 0 ||
      !items || items->size() > 256) return Update::kInvalid;
  if (has_frame_ && id <= frame_id_) return Update::kStale;
  std::vector<Item> next;
  for (const auto& entry : *items) {
    const auto* box = Get(&entry, "bbox");
    Item item{};
    double confidence = 0;
    item.text = WideText(Get(&entry, "translatedText"));
    if (item.text.empty() || !Number(Get(&entry, "confidence"), &confidence) ||
        confidence < 0 || confidence > 1 || !Number(Get(box, "x"), &item.x) ||
        !Number(Get(box, "y"), &item.y) || !Number(Get(box, "width"), &item.width) ||
        !Number(Get(box, "height"), &item.height) || item.width <= 0 || item.height <= 0 ||
        !std::isfinite(item.x + item.width) || !std::isfinite(item.y + item.height)) continue;
    const double right = (std::min)(static_cast<double>(width), item.x + item.width);
    const double bottom = (std::min)(static_cast<double>(height), item.y + item.height);
    item.x = (std::max)(0.0, item.x);
    item.y = (std::max)(0.0, item.y);
    item.width = right - item.x;
    item.height = bottom - item.y;
    if (item.width > 0 && item.height > 0) next.push_back(std::move(item));
  }
  items_ = std::move(next);
  width_ = static_cast<double>(width);
  height_ = static_cast<double>(height);
  frame_id_ = id;
  has_frame_ = true;
  return Update::kAccepted;
}

void OverlayRenderer::Clear() {
  items_.clear();
  // Stay in rendering mode with an empty frame, including before the next ID.
  has_frame_ = true;
  width_ = height_ = 0;
  frame_id_ = -1;
}

void OverlayRenderer::Paint(HDC dc, const RECT& client) const {
  if (!has_frame_ || width_ <= 0 || height_ <= 0) return;
  const double sx = (client.right - client.left) / width_;
  const double sy = (client.bottom - client.top) / height_;
  if (sx <= 0 || sy <= 0) return;
  HBRUSH background = CreateSolidBrush(RGB(24, 28, 36));
  if (!background) return;
  for (const auto& item : items_) {
    RECT box{client.left + static_cast<LONG>(std::floor(item.x * sx)),
      client.top + static_cast<LONG>(std::floor(item.y * sy)),
      client.left + static_cast<LONG>(std::ceil((item.x + item.width) * sx)),
      client.top + static_cast<LONG>(std::ceil((item.y + item.height) * sy))};
    if (box.right <= box.left || box.bottom <= box.top) continue;
    FillRect(dc, &box, background);
    const int saved = SaveDC(dc);
    if (!saved) continue;
    IntersectClipRect(dc, box.left, box.top, box.right, box.bottom);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    // Fit wrapped text to the pixel box, with clipping at the minimum size.
    HFONT font = nullptr;
    for (int size = (std::min)(32L, box.bottom - box.top); size >= 8; --size) {
      HFONT candidate = CreateFontW(-size, 0, 0, 0, FW_NORMAL, FALSE, FALSE,
          FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
          CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Malgun Gothic");
      if (!candidate) break;
      if (font) DeleteObject(font);
      font = candidate;
      const HGDIOBJ old = SelectObject(dc, font);
      RECT measured{0, 0, box.right - box.left, 0};
      DrawTextW(dc, item.text.c_str(), -1, &measured, DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX);
      SelectObject(dc, old);
      if (measured.bottom <= box.bottom - box.top && measured.right <= box.right - box.left) break;
    }
    if (font) SelectObject(dc, font);
    DrawTextW(dc, item.text.c_str(), -1, &box, DT_WORDBREAK | DT_NOPREFIX);
    RestoreDC(dc, saved);
    if (font) DeleteObject(font);
  }
  DeleteObject(background);
}

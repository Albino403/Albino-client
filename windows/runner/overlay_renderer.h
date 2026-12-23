#ifndef RUNNER_OVERLAY_RENDERER_H_
#define RUNNER_OVERLAY_RENDERER_H_

#include <windows.h>
#include <flutter/encodable_value.h>

#include <cstdint>
#include <string>
#include <vector>

// Owns the latest capture-local frame. Coordinates are projected at paint time
// so resizing the target does not apply DPI scaling a second time.
class OverlayRenderer {
 public:
  enum class Update { kAccepted, kStale, kInvalid };
  Update SetFrame(const flutter::EncodableValue* value);
  void Clear();
  // Applies to every later paint, also after Clear. Returns false and changes
  // nothing when the arguments are invalid.
  bool SetStyle(const flutter::EncodableValue* value);
  flutter::EncodableValue Style() const;
  bool has_frame() const { return has_frame_; }
  void Paint(HDC dc, const RECT& client) const;

 private:
  struct Item {
    double x, y, width, height;
    std::wstring text;
  };
  bool has_frame_ = false;
  int64_t frame_id_ = -1;
  double width_ = 0, height_ = 0;
  std::vector<Item> items_;
  double text_scale_ = 1;
  bool high_contrast_ = false;
};

#endif  // RUNNER_OVERLAY_RENDERER_H_

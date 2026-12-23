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
  // Text color, background color and background opacity. High contrast wins.
  bool SetColors(const flutter::EncodableValue* value);
  // Moves every translation by a fraction of the client size, up to a half.
  bool SetOffset(const flutter::EncodableValue* value);
  // Whether the background lets the target show through.
  bool translucent() const { return !high_contrast_ && opacity_ < 255; }
  bool has_frame() const { return has_frame_; }
  // Paints opaque boxes. Everything outside of them is left as it is.
  void Paint(HDC dc, const RECT& client) const;
  // Paints premultiplied ARGB for UpdateLayeredWindow. |pixels| is the top-down
  // 32-bit bitmap of |width| by |height| that is selected into |dc|.
  void PaintTranslucent(HDC dc, uint32_t* pixels, int width, int height) const;

 private:
  struct Item {
    double x, y, width, height;
    std::wstring text;
    // Slanted text is drawn in its own box instead. Degrees clockwise, or 0.
    double angle = 0;
    double center_x = 0, center_y = 0, tilt_width = 0, tilt_height = 0;
  };
  void PaintItems(HDC dc, const RECT& client, COLORREF text_color,
                  COLORREF background_color, DWORD quality) const;
  bool has_frame_ = false;
  int64_t frame_id_ = -1;
  double width_ = 0, height_ = 0;
  std::vector<Item> items_;
  double text_scale_ = 1;
  bool high_contrast_ = false;
  COLORREF text_color_ = RGB(255, 255, 255);
  COLORREF background_color_ = RGB(23, 27, 39);
  int opacity_ = 255;
  double offset_x_ = 0, offset_y_ = 0;
};

#endif  // RUNNER_OVERLAY_RENDERER_H_

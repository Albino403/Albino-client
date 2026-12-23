#include "overlay_renderer.h"

#include <algorithm>
#include <array>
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
// Reads 0xRRGGBB.
bool ReadColor(const Value* value, COLORREF* result) {
  int64_t color = 0;
  if (!Integer(value, &color) || color < 0 || color > 0xFFFFFF) return false;
  *result = RGB((color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF);
  return true;
}

HFONT CreateTextFont(int size, DWORD quality = CLEARTYPE_QUALITY) {
  return CreateFontW(-size, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      quality, DEFAULT_PITCH, L"Malgun Gothic");
}

// Size of |text| wrapped at |width|. Empty when the font cannot be created.
SIZE MeasureText(HDC dc, const std::wstring& text, int size, LONG width) {
  HFONT font = CreateTextFont(size);
  if (!font) return {};
  const HGDIOBJ old = SelectObject(dc, font);
  RECT measured{0, 0, width, 0};
  DrawTextW(dc, text.c_str(), -1, &measured,
      DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX);
  SelectObject(dc, old);
  DeleteObject(font);
  return {measured.right, measured.bottom};
}

// Largest size whose wrapped text fits the box, or the minimum size.
int FitText(HDC dc, const std::wstring& text, const RECT& box) {
  const LONG width = box.right - box.left, height = box.bottom - box.top;
  int size = static_cast<int>((std::max)(8L, (std::min)(32L, height)));
  for (; size > 8; --size) {
    const SIZE measured = MeasureText(dc, text, size, width);
    if (measured.cx > 0 && measured.cx <= width && measured.cy <= height) break;
  }
  return size;
}

bool Overlaps(const RECT& box, const std::vector<RECT>& boxes, size_t self) {
  RECT common{};
  for (size_t i = 0; i < boxes.size(); ++i) {
    if (i != self && IntersectRect(&common, &box, &boxes[i])) return true;
  }
  return false;
}

// Moves |box| but keeps it inside |client|, where its text can be read.
void MoveInside(const RECT& client, LONG dx, LONG dy, RECT* box) {
  dx = (std::max)((std::min)(dx, client.right - box->right),
      client.left - box->left);
  dy = (std::max)((std::min)(dy, client.bottom - box->bottom),
      client.top - box->top);
  OffsetRect(box, dx, dy);
}

// Grows |boxes[self]| around its center for larger text. Stays inside the
// client and off the other boxes, using a smaller size when space is short.
int EnlargeText(HDC dc, const std::wstring& text, int fitted, double scale,
                const RECT& client, std::vector<RECT>* boxes, size_t self) {
  const RECT base = (*boxes)[self];
  const LONG width = base.right - base.left, height = base.bottom - base.top;
  const LONG client_width = client.right - client.left;
  const LONG client_height = client.bottom - client.top;
  const LONG wrap = (std::min)(client_width, std::lround(width * scale));
  for (int size = static_cast<int>(std::lround(fitted * scale)); size > fitted;
       --size) {
    const SIZE measured = MeasureText(dc, text, size, wrap);
    const LONG next_width = (std::max)(width, measured.cx);
    const LONG next_height = (std::max)(height, measured.cy);
    if (measured.cx <= 0 || measured.cx > wrap || next_height > client_height) {
      continue;
    }
    const LONG left = std::clamp(base.left - (next_width - width) / 2,
        client.left, client.right - next_width);
    const LONG top = std::clamp(base.top - (next_height - height) / 2,
        client.top, client.bottom - next_height);
    const RECT next{left, top, left + next_width, top + next_height};
    if (Overlaps(next, *boxes, self)) continue;
    (*boxes)[self] = next;
    return size;
  }
  return fitted;
}

// Corners of a |size| box turned clockwise by |angle| degrees, in drawing order.
std::array<POINT, 4> TiltedCorners(double x, double y, SIZE size, double angle) {
  const double radians = angle * 3.14159265358979323846 / 180;
  const double cosine = std::cos(radians), sine = std::sin(radians);
  const double right = size.cx / 2.0, bottom = size.cy / 2.0;
  const auto turn = [=](double u, double v) {
    return POINT{std::lround(x + u * cosine - v * sine),
        std::lround(y + u * sine + v * cosine)};
  };
  return {turn(-right, -bottom), turn(right, -bottom), turn(right, bottom),
      turn(-right, bottom)};
}

RECT TiltedBounds(double x, double y, SIZE size, double angle) {
  const auto corners = TiltedCorners(x, y, size, angle);
  RECT bounds{corners[0].x, corners[0].y, corners[0].x, corners[0].y};
  for (const POINT& corner : corners) {
    bounds.left = (std::min)(bounds.left, corner.x);
    bounds.top = (std::min)(bounds.top, corner.y);
    bounds.right = (std::max)(bounds.right, corner.x);
    bounds.bottom = (std::max)(bounds.bottom, corner.y);
  }
  return bounds;
}

POINT Center(const RECT& box) {
  return {(box.left + box.right) / 2, (box.top + box.bottom) / 2};
}

// Like EnlargeText for a slanted box, which keeps its center. |tilted| is the
// box before turning and |boxes[self]| the upright rectangle around it.
int EnlargeTilted(HDC dc, const std::wstring& text, int fitted, double scale,
                  double angle, const RECT& client, SIZE* tilted,
                  std::vector<RECT>* boxes, size_t self) {
  const POINT center = Center((*boxes)[self]);
  const LONG wrap = std::lround(tilted->cx * scale);
  for (int size = static_cast<int>(std::lround(fitted * scale)); size > fitted;
       --size) {
    const SIZE measured = MeasureText(dc, text, size, wrap);
    if (measured.cx <= 0 || measured.cx > wrap) continue;
    const SIZE next{(std::max)(tilted->cx, measured.cx),
        (std::max)(tilted->cy, measured.cy)};
    const RECT bounds = TiltedBounds(center.x, center.y, next, angle);
    if (bounds.left < client.left || bounds.top < client.top ||
        bounds.right > client.right || bounds.bottom > client.bottom ||
        Overlaps(bounds, *boxes, self)) continue;
    *tilted = next;
    (*boxes)[self] = bounds;
    return size;
  }
  return fitted;
}

// Draws slanted text whose upright bounds are centered on |center|.
void DrawTilted(HDC dc, const std::wstring& text, POINT center, SIZE size,
                double angle, HBRUSH background, bool border) {
  const auto corners = TiltedCorners(center.x, center.y, size, angle);
  // The rectangle functions cannot turn, so the box is drawn as a polygon.
  HPEN pen = border ? CreatePen(PS_SOLID, 1, RGB(255, 255, 255)) : nullptr;
  SelectObject(dc, pen ? pen : GetStockObject(NULL_PEN));
  SelectObject(dc, background);
  HRGN region = CreatePolygonRgn(corners.data(), 4, WINDING);
  if (region) FillRgn(dc, region, background);
  if (pen) Polygon(dc, corners.data(), 4);
  if (region) {
    ExtSelectClipRgn(dc, region, RGN_AND);
    DeleteObject(region);
  }
  const double radians = angle * 3.14159265358979323846 / 180;
  const float cosine = static_cast<float>(std::cos(radians));
  const float sine = static_cast<float>(std::sin(radians));
  const XFORM turn{cosine, sine, -sine, cosine,
      static_cast<float>(center.x), static_cast<float>(center.y)};
  if (SetGraphicsMode(dc, GM_ADVANCED) && SetWorldTransform(dc, &turn)) {
    RECT area{-size.cx / 2, -size.cy / 2, size.cx - size.cx / 2,
        size.cy - size.cy / 2};
    DrawTextW(dc, text.c_str(), -1, &area, DT_WORDBREAK | DT_NOPREFIX);
  }
  // The caller restores the DC, which also releases the pen.
  SelectObject(dc, GetStockObject(NULL_PEN));
  if (pen) DeleteObject(pen);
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
    // An invalid tilt leaves the text level.
    const auto* tilt = Get(&entry, "tilt");
    double angle = 0;
    if (Number(Get(tilt, "angle"), &angle) && std::abs(angle) <= 180 &&
        Number(Get(tilt, "centerX"), &item.center_x) &&
        Number(Get(tilt, "centerY"), &item.center_y) &&
        Number(Get(tilt, "width"), &item.tilt_width) &&
        Number(Get(tilt, "height"), &item.tilt_height) &&
        item.center_x >= 0 && item.center_x <= width &&
        item.center_y >= 0 && item.center_y <= height &&
        item.tilt_width > 0 && item.tilt_width <= 2.0 * (width + height) &&
        item.tilt_height > 0 && item.tilt_height <= 2.0 * (width + height)) {
      item.angle = angle;
    }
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

bool OverlayRenderer::SetStyle(const Value* value) {
  double scale = 0;
  const auto* contrast_value = Get(value, "highContrast");
  const auto* contrast = contrast_value ? std::get_if<bool>(contrast_value) : nullptr;
  if (!Number(Get(value, "textScale"), &scale) || scale < 1 || scale > 2 ||
      !contrast) return false;
  text_scale_ = scale;
  high_contrast_ = *contrast;
  return true;
}

Value OverlayRenderer::Style() const {
  return Value(Map{{Value("textScale"), Value(text_scale_)},
      {Value("highContrast"), Value(high_contrast_)}});
}

bool OverlayRenderer::SetColors(const Value* value) {
  COLORREF text = 0, background = 0;
  double opacity = 0;
  if (!ReadColor(Get(value, "textColor"), &text) ||
      !ReadColor(Get(value, "backgroundColor"), &background) ||
      !Number(Get(value, "backgroundOpacity"), &opacity) || opacity < 0 ||
      opacity > 1) return false;
  text_color_ = text;
  background_color_ = background;
  opacity_ = static_cast<int>(std::lround(opacity * 255));
  return true;
}

bool OverlayRenderer::SetOffset(const Value* value) {
  double x = 0, y = 0;
  if (!Number(Get(value, "x"), &x) || !Number(Get(value, "y"), &y) ||
      std::abs(x) > 0.5 || std::abs(y) > 0.5) return false;
  offset_x_ = x;
  offset_y_ = y;
  return true;
}

void OverlayRenderer::Paint(HDC dc, const RECT& client) const {
  if (high_contrast_) {
    PaintItems(dc, client, RGB(255, 229, 0), RGB(0, 0, 0), CLEARTYPE_QUALITY);
    return;
  }
  // The window treats exactly this color as a hole.
  const auto visible = [](COLORREF color) {
    return color == RGB(255, 0, 255) ? RGB(254, 0, 255) : color;
  };
  PaintItems(dc, client, visible(text_color_), visible(background_color_),
      CLEARTYPE_QUALITY);
}

void OverlayRenderer::PaintTranslucent(HDC dc, uint32_t* pixels, int width,
                                       int height) const {
  const RECT client{0, 0, width, height};
  FillRect(dc, &client, static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));
  // GDI does not write alpha. Red marks a box and green the text coverage.
  PaintItems(dc, client, RGB(255, 255, 0), RGB(255, 0, 0), ANTIALIASED_QUALITY);
  GdiFlush();
  const size_t count = static_cast<size_t>(width) * height;
  const uint32_t opacity = static_cast<uint32_t>(opacity_);
  for (size_t i = 0; i < count; ++i) {
    const uint32_t mask = pixels[i];
    if (!(mask & 0xFF0000)) {
      pixels[i] = 0;
      continue;
    }
    const uint32_t text = (mask >> 8) & 0xFF;
    const uint32_t back = (255 - text) * opacity / 255;
    const auto mix = [text, back](uint32_t front, uint32_t behind) {
      return (front * text + behind * back) / 255;
    };
    pixels[i] = (text + back) << 24 |
        mix(GetRValue(text_color_), GetRValue(background_color_)) << 16 |
        mix(GetGValue(text_color_), GetGValue(background_color_)) << 8 |
        mix(GetBValue(text_color_), GetBValue(background_color_));
  }
}

void OverlayRenderer::PaintItems(HDC dc, const RECT& client,
                                 COLORREF text_color, COLORREF background_color,
                                 DWORD quality) const {
  if (!has_frame_ || width_ <= 0 || height_ <= 0) return;
  const double sx = (client.right - client.left) / width_;
  const double sy = (client.bottom - client.top) / height_;
  if (sx <= 0 || sy <= 0) return;
  HBRUSH background = CreateSolidBrush(background_color);
  if (!background) return;
  std::vector<RECT> boxes;
  // Boxes of slanted items before turning. |boxes| has the rectangles around.
  std::vector<SIZE> tilted(items_.size());
  for (const auto& item : items_) {
    if (item.angle != 0) {
      const double scale = (sx + sy) / 2;
      SIZE& size = tilted[boxes.size()];
      size = {(std::max)(1L, std::lround(item.tilt_width * scale)),
          (std::max)(1L, std::lround(item.tilt_height * scale))};
      boxes.push_back(TiltedBounds(client.left + item.center_x * sx,
          client.top + item.center_y * sy, size, item.angle));
      continue;
    }
    boxes.push_back({client.left + static_cast<LONG>(std::floor(item.x * sx)),
      client.top + static_cast<LONG>(std::floor(item.y * sy)),
      client.left + static_cast<LONG>(std::ceil((item.x + item.width) * sx)),
      client.top + static_cast<LONG>(std::ceil((item.y + item.height) * sy))});
  }
  const std::vector<RECT> originals = boxes;
  const std::vector<SIZE> tilted_originals = tilted;
  std::vector<int> fitted(items_.size()), sizes(items_.size());
  for (size_t i = 0; i < items_.size(); ++i) {
    if (IsRectEmpty(&boxes[i])) continue;
    const RECT level{0, 0, tilted[i].cx, tilted[i].cy};
    fitted[i] = sizes[i] = FitText(dc, items_[i].text,
        items_[i].angle != 0 ? level : boxes[i]);
  }
  // Grow every item a little per pass so that close lines, such as a menu,
  // share the space instead of the first one taking all of it.
  constexpr int kPasses = 4;
  for (int pass = 1; text_scale_ > 1 && pass <= kPasses; ++pass) {
    const double scale = 1 + (text_scale_ - 1) * pass / kPasses;
    for (size_t i = 0; i < items_.size(); ++i) {
      if (IsRectEmpty(&originals[i])) continue;
      const RECT previous = boxes[i];
      const SIZE previous_tilted = tilted[i];
      boxes[i] = originals[i];
      tilted[i] = tilted_originals[i];
      const double angle = items_[i].angle;
      const int size = angle != 0
          ? EnlargeTilted(dc, items_[i].text, fitted[i], scale, angle, client,
                &tilted[i], &boxes, i)
          : EnlargeText(dc, items_[i].text, fitted[i], scale, client, &boxes,
                i);
      if (size > sizes[i]) {
        sizes[i] = size;
      } else {
        boxes[i] = previous;
        tilted[i] = previous_tilted;
      }
    }
  }
  const LONG dx = std::lround(offset_x_ * (client.right - client.left));
  const LONG dy = std::lround(offset_y_ * (client.bottom - client.top));
  for (size_t i = 0; i < items_.size(); ++i) {
    const auto& text = items_[i].text;
    if (IsRectEmpty(&boxes[i])) continue;
    const int size = sizes[i];
    RECT box = boxes[i];
    if (dx || dy) MoveInside(client, dx, dy, &box);
    const int saved = SaveDC(dc);
    if (!saved) continue;
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, text_color);
    HFONT font = CreateTextFont(size, quality);
    if (font) SelectObject(dc, font);
    if (items_[i].angle != 0) {
      DrawTilted(dc, text, Center(box), tilted[i], items_[i].angle, background,
          high_contrast_);
    } else {
      FillRect(dc, &box, background);
      if (high_contrast_) {
        RECT border = box;
        InflateRect(&border, 1, 1);
        FrameRect(dc, &border,
            static_cast<HBRUSH>(GetStockObject(WHITE_BRUSH)));
      }
      IntersectClipRect(dc, box.left, box.top, box.right, box.bottom);
      DrawTextW(dc, text.c_str(), -1, &box, DT_WORDBREAK | DT_NOPREFIX);
    }
    RestoreDC(dc, saved);
    if (font) DeleteObject(font);
  }
  DeleteObject(background);
}

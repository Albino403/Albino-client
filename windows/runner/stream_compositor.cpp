#include "stream_compositor.h"

#include <d2d1_1helper.h>
#include <dxgi.h>

#include <algorithm>
#include <cmath>
#include <utility>

namespace {

constexpr float kMinFontSize = 12;
constexpr float kBoxPadding = 3;
constexpr wchar_t kFallbackFont[] = L"Malgun Gothic";
constexpr wchar_t kFontPath[] =
    L"\\data\\flutter_assets\\assets\\fonts\\NotoSansKR.ttf";
// The last rows of a maximized window can be missing from its image.
constexpr float kMaxMissing = 64;

std::wstring AppFolder() {
  std::wstring path(32768, L'\0');
  path.resize(GetModuleFileNameW(nullptr, path.data(),
                                 static_cast<DWORD>(path.size())));
  return path.substr(0, path.find_last_of(L'\\'));
}

D2D1_BITMAP_PROPERTIES1 BitmapProperties(D2D1_BITMAP_OPTIONS options,
                                         D2D1_ALPHA_MODE alpha) {
  return D2D1::BitmapProperties1(
      options, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, alpha), 96, 96);
}

}  // namespace

StreamCompositor::StreamCompositor(ID3D11Device* device, UINT width,
                                   UINT height)
    : width_(width), height_(height) {
  device->GetImmediateContext(d3d_context_.put());
  winrt::com_ptr<IDXGIDevice> dxgi_device;
  winrt::check_hresult(device->QueryInterface(dxgi_device.put()));
  // Best effort: a game that fills the GPU should not starve the broadcast.
  static_cast<void>(dxgi_device->SetGPUThreadPriority(7));

  D3D11_TEXTURE2D_DESC desc{};
  desc.Width = width;
  desc.Height = height;
  desc.MipLevels = 1;
  desc.ArraySize = 1;
  desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  desc.SampleDesc.Count = 1;
  desc.BindFlags = D3D11_BIND_RENDER_TARGET;
  winrt::check_hresult(
      device->CreateTexture2D(&desc, nullptr, picture_.put()));
  desc.BindFlags = 0;
  desc.Usage = D3D11_USAGE_STAGING;
  desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
  for (auto& texture : staging_) {
    winrt::check_hresult(
        device->CreateTexture2D(&desc, nullptr, texture.put()));
  }

  winrt::com_ptr<ID2D1Factory1> factory;
  winrt::check_hresult(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED,
                                         __uuidof(ID2D1Factory1),
                                         factory.put_void()));
  winrt::com_ptr<ID2D1Device> d2d_device;
  winrt::check_hresult(
      factory->CreateDevice(dxgi_device.get(), d2d_device.put()));
  winrt::check_hresult(d2d_device->CreateDeviceContext(
      D2D1_DEVICE_CONTEXT_OPTIONS_NONE, context_.put()));

  const auto target_properties = BitmapProperties(
      D2D1_BITMAP_OPTIONS_TARGET | D2D1_BITMAP_OPTIONS_CANNOT_DRAW,
      D2D1_ALPHA_MODE_IGNORE);
  winrt::check_hresult(context_->CreateBitmapFromDxgiSurface(
      picture_.as<IDXGISurface>().get(), &target_properties, target_.put()));
  const auto layer_properties = BitmapProperties(
      D2D1_BITMAP_OPTIONS_TARGET, D2D1_ALPHA_MODE_PREMULTIPLIED);
  winrt::check_hresult(context_->CreateBitmap(D2D1::SizeU(width, height),
                                              nullptr, 0, &layer_properties,
                                              caption_layer_.put()));
  winrt::check_hresult(context_->CreateSolidColorBrush(
      D2D1::ColorF(D2D1::ColorF::White), text_brush_.put()));
  // Temporary style until the caption design is decided.
  winrt::check_hresult(context_->CreateSolidColorBrush(
      D2D1::ColorF(0x181C24, 0.92f), box_brush_.put()));
  // ClearType fringes would be visible in a video.
  context_->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);

  winrt::check_hresult(DWriteCreateFactory(
      DWRITE_FACTORY_TYPE_ISOLATED, __uuidof(IDWriteFactory3),
      reinterpret_cast<::IUnknown**>(write_factory_.put())));
  LoadFont();
}

void StreamCompositor::LoadFont() {
  font_family_ = kFallbackFont;
  try {
    const auto factory = write_factory_.as<IDWriteFactory5>();
    winrt::com_ptr<IDWriteFontFile> file;
    winrt::check_hresult(factory->CreateFontFileReference(
        (AppFolder() + kFontPath).c_str(), nullptr, file.put()));
    winrt::com_ptr<IDWriteFontSetBuilder1> builder;
    winrt::check_hresult(factory->CreateFontSetBuilder(builder.put()));
    winrt::check_hresult(builder->AddFontFile(file.get()));
    winrt::com_ptr<IDWriteFontSet> set;
    winrt::check_hresult(builder->CreateFontSet(set.put()));
    winrt::com_ptr<IDWriteFontCollection1> collection;
    winrt::check_hresult(
        factory->CreateFontCollectionFromFontSet(set.get(), collection.put()));
    winrt::com_ptr<IDWriteFontFamily> family;
    winrt::check_hresult(static_cast<IDWriteFontCollection*>(collection.get())
                             ->GetFontFamily(0, family.put()));
    winrt::com_ptr<IDWriteLocalizedStrings> names;
    winrt::check_hresult(family->GetFamilyNames(names.put()));
    UINT32 length = 0;
    winrt::check_hresult(names->GetStringLength(0, &length));
    std::wstring name(static_cast<std::size_t>(length) + 1, L'\0');
    winrt::check_hresult(names->GetString(0, name.data(), length + 1));
    name.resize(length);
    fonts_ = collection;
    font_family_ = name;
  } catch (const winrt::hresult_error&) {
    // Windows always has the fallback font.
  }
}

void StreamCompositor::SetCaptions(StreamCaptions captions) {
  captions_ = std::move(captions);
  captions_changed_ = true;
}

winrt::com_ptr<IDWriteTextLayout> StreamCompositor::Layout(
    const std::wstring& text, float size, float width) const {
  winrt::com_ptr<IDWriteTextFormat> format;
  winrt::check_hresult(write_factory_->CreateTextFormat(
      font_family_.c_str(), fonts_.get(), DWRITE_FONT_WEIGHT_MEDIUM,
      DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, size, L"ko-kr",
      format.put()));
  winrt::com_ptr<IDWriteTextLayout> layout;
  winrt::check_hresult(write_factory_->CreateTextLayout(
      text.c_str(), static_cast<UINT32>(text.size()), format.get(), width,
      static_cast<float>(height_), layout.put()));
  return layout;
}

void StreamCompositor::DrawCaptions(const D2D1_RECT_F& target, float scale_x,
                                    float scale_y) {
  context_->SetTarget(caption_layer_.get());
  context_->BeginDraw();
  context_->Clear(D2D1::ColorF(0, 0));
  for (const auto& item : captions_.items) {
    const float width = std::max(item.width * scale_x, kMinFontSize);
    const float height = std::max(item.height * scale_y, kMinFontSize);
    // The largest size whose lines still fit into the original text's box.
    float low = kMinFontSize;
    float high = std::max(height, kMinFontSize);
    DWRITE_TEXT_METRICS metrics{};
    for (int i = 0; i < 7; ++i) {
      const float size = (low + high) / 2;
      winrt::check_hresult(
          Layout(item.text, size, width)->GetMetrics(&metrics));
      if (metrics.height <= height * 1.15f && metrics.width <= width) {
        low = size;
      } else {
        high = size;
      }
    }
    const auto layout = Layout(item.text, low, width);
    winrt::check_hresult(layout->GetMetrics(&metrics));

    const float box_width =
        std::max(width, metrics.width) + 2 * kBoxPadding;
    const float box_height =
        std::max(height, metrics.height) + 2 * kBoxPadding;
    const float left = std::clamp(
        target.left + item.x * scale_x - kBoxPadding, target.left,
        std::max(target.left, target.right - box_width));
    const float top = std::clamp(
        target.top + item.y * scale_y - kBoxPadding, target.top,
        std::max(target.top, target.bottom - box_height));
    context_->FillRectangle(
        D2D1::RectF(left, top, left + box_width, top + box_height),
        box_brush_.get());
    context_->DrawTextLayout(
        D2D1::Point2F(left + kBoxPadding,
                      top + (box_height - metrics.height) / 2),
        layout.get(), text_brush_.get(), D2D1_DRAW_TEXT_OPTIONS_CLIP);
  }
  winrt::check_hresult(context_->EndDraw());
}

void StreamCompositor::Compose(ID3D11Texture2D* texture,
                               const CaptureRegion& area) {
  if (source_texture_.get() != texture) {
    source_texture_.copy_from(texture);
    source_ = nullptr;
    const auto properties =
        BitmapProperties(D2D1_BITMAP_OPTIONS_NONE, D2D1_ALPHA_MODE_IGNORE);
    winrt::check_hresult(context_->CreateBitmapFromDxgiSurface(
        source_texture_.as<IDXGISurface>().get(), &properties, source_.put()));
  }

  const auto area_width = static_cast<float>(area.width);
  const auto area_height = static_cast<float>(area.height);
  const float scale = std::min(static_cast<float>(width_) / area_width,
                               static_cast<float>(height_) / area_height);
  const float left =
      std::round((static_cast<float>(width_) - area_width * scale) / 2);
  const float top =
      std::round((static_cast<float>(height_) - area_height * scale) / 2);
  const auto target = D2D1::RectF(left, top, left + area_width * scale,
                                  top + area_height * scale);

  const bool has_captions = !captions_.items.empty();
  if (has_captions &&
      (captions_changed_ || target.left != caption_target_.left ||
       target.top != caption_target_.top ||
       target.right != caption_target_.right ||
       target.bottom != caption_target_.bottom)) {
    // After a resize the last translation is still for the previous size.
    const auto ratio = [](float now, float before) {
      return std::abs(now - before) <= kMaxMissing ? 1 : now / before;
    };
    DrawCaptions(target, scale * ratio(area_width, captions_.frame_width),
                 scale * ratio(area_height, captions_.frame_height));
    caption_target_ = target;
  }
  captions_changed_ = false;

  context_->SetTarget(target_.get());
  context_->BeginDraw();
  context_->Clear(D2D1::ColorF(D2D1::ColorF::Black));
  const auto source =
      D2D1::RectF(static_cast<float>(area.x), static_cast<float>(area.y),
                  static_cast<float>(area.x) + area_width,
                  static_cast<float>(area.y) + area_height);
  context_->DrawBitmap(source_.get(), &target, 1,
                       D2D1_INTERPOLATION_MODE_HIGH_QUALITY_CUBIC, &source);
  if (has_captions) {
    context_->DrawBitmap(caption_layer_.get());
  }
  winrt::check_hresult(context_->EndDraw());
  const auto free = (first_waiting_ + waiting_) % staging_.size();
  d3d_context_->CopyResource(staging_[free].get(), picture_.get());
  d3d_context_->Flush();
  ++waiting_;
}

bool StreamCompositor::Read(BYTE* pixels, UINT stride) {
  if (waiting_ == 0) {
    return false;
  }
  auto* texture = staging_[first_waiting_].get();
  D3D11_MAPPED_SUBRESOURCE mapped{};
  const auto result = d3d_context_->Map(
      texture, 0, D3D11_MAP_READ, D3D11_MAP_FLAG_DO_NOT_WAIT, &mapped);
  if (result == DXGI_ERROR_WAS_STILL_DRAWING) {
    return false;
  }
  winrt::check_hresult(result);
  const auto* from = static_cast<const BYTE*>(mapped.pData);
  for (UINT y = 0; y < height_; ++y) {
    std::copy_n(from + static_cast<std::size_t>(y) * mapped.RowPitch,
                static_cast<std::size_t>(width_) * 4,
                pixels + static_cast<std::size_t>(y) * stride);
  }
  d3d_context_->Unmap(texture, 0);
  first_waiting_ = (first_waiting_ + 1) % staging_.size();
  --waiting_;
  return true;
}

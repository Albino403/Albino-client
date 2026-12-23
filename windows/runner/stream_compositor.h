#ifndef RUNNER_STREAM_COMPOSITOR_H_
#define RUNNER_STREAM_COMPOSITOR_H_

#include <Windows.h>
#include <unknwn.h>

#include <d2d1_1.h>
#include <d3d11.h>
#include <dwrite_3.h>
#include <winrt/base.h>

#include <array>
#include <cstddef>
#include <string>
#include <vector>

#include "capture_session.h"

struct StreamCaption {
  std::wstring text;
  // Pixels of the translated frame.
  float x = 0;
  float y = 0;
  float width = 0;
  float height = 0;
};

struct StreamCaptions {
  float frame_width = 0;
  float frame_height = 0;
  std::vector<StreamCaption> items;
};

// Fits a captured frame into the broadcast picture on the GPU and draws the
// translations over their original text. Methods throw winrt::hresult_error.
class StreamCompositor {
 public:
  StreamCompositor(ID3D11Device* device, UINT width, UINT height);

  void SetCaptions(StreamCaptions captions);

  // False while the GPU still works on all earlier pictures.
  bool CanCompose() const { return waiting_ < staging_.size(); }

  // Uses the device's immediate context. Needs CanCompose().
  void Compose(ID3D11Texture2D* texture, const CaptureRegion& area);

  // Copies the oldest composed picture that was not read yet as BGRA rows.
  // Returns false at once if the GPU has not finished one.
  bool Read(BYTE* pixels, UINT stride);

 private:
  void LoadFont();
  void DrawCaptions(const D2D1_RECT_F& target, float scale_x, float scale_y);
  winrt::com_ptr<IDWriteTextLayout> Layout(const std::wstring& text, float size,
                                           float width) const;

  const UINT width_;
  const UINT height_;
  winrt::com_ptr<ID3D11DeviceContext> d3d_context_;
  winrt::com_ptr<ID3D11Texture2D> picture_;
  // Pictures on their way from the GPU, oldest at first_waiting_.
  std::array<winrt::com_ptr<ID3D11Texture2D>, 3> staging_;
  std::size_t first_waiting_ = 0;
  std::size_t waiting_ = 0;
  winrt::com_ptr<ID2D1DeviceContext> context_;
  winrt::com_ptr<ID2D1Bitmap1> target_;
  winrt::com_ptr<ID2D1Bitmap1> caption_layer_;
  winrt::com_ptr<ID2D1SolidColorBrush> text_brush_;
  winrt::com_ptr<ID2D1SolidColorBrush> box_brush_;
  winrt::com_ptr<IDWriteFactory3> write_factory_;
  winrt::com_ptr<IDWriteFontCollection1> fonts_;
  std::wstring font_family_;

  winrt::com_ptr<ID3D11Texture2D> source_texture_;
  winrt::com_ptr<ID2D1Bitmap1> source_;

  StreamCaptions captions_;
  bool captions_changed_ = false;
  // Where the captions were last drawn.
  D2D1_RECT_F caption_target_{};
};

#endif  // RUNNER_STREAM_COMPOSITOR_H_

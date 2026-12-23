#include "capture_session.h"

#include <d3d11_4.h>
#include <dwmapi.h>
#include <dxgi.h>
#include <ocidl.h>
#include <wincodec.h>
#include <windows.graphics.capture.interop.h>
#include <windows.graphics.directx.direct3d11.interop.h>
#include <winrt/Windows.Foundation.Metadata.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Graphics.Capture.h>
#include <winrt/Windows.Graphics.DirectX.Direct3D11.h>
#include <winrt/Windows.Graphics.DirectX.h>
#include <winrt/base.h>

#include <algorithm>
#include <atomic>
#include <mutex>

namespace {

namespace wgc = winrt::Windows::Graphics::Capture;
namespace wgd = winrt::Windows::Graphics::DirectX;
namespace wgd3d = winrt::Windows::Graphics::DirectX::Direct3D11;

using CaptureItemAbi = ABI::Windows::Graphics::Capture::IGraphicsCaptureItem;
using ::Windows::Graphics::DirectX::Direct3D11::IDirect3DDxgiInterfaceAccess;

constexpr auto kPixelFormat = wgd::DirectXPixelFormat::B8G8R8A8UIntNormalized;
constexpr int kFrameBuffers = 2;
constexpr int kMaximizedOverhang = 64;
// DWMWA_VISIBLE_FRAME_BORDER_THICKNESS. Needs Windows 11.
constexpr DWORD kVisibleFrameBorderThickness = 37;
constexpr float kJpegQuality = 0.92f;
// Video black can be slightly above zero.
constexpr BYTE kMaxBlack = 8;
// Windows 11 draws gray rounded corners into the image of a window.
constexpr UINT kCornerSize = 24;
// Largest gray image. Letters stay recognizable at half the size of a 1440p
// screen.
constexpr UINT kMaxGrayWidth = 1280;
constexpr UINT kMaxGrayHeight = 720;

winrt::com_ptr<ID3D11Device> CreateDevice() {
  winrt::com_ptr<ID3D11Device> device;
  HRESULT hr = E_FAIL;
  for (const auto driver : {D3D_DRIVER_TYPE_HARDWARE, D3D_DRIVER_TYPE_WARP}) {
    hr = D3D11CreateDevice(nullptr, driver, nullptr,
                           D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0,
                           D3D11_SDK_VERSION, device.put(), nullptr, nullptr);
    if (SUCCEEDED(hr)) {
      break;
    }
  }
  winrt::check_hresult(hr);

  // The immediate context is used from the platform thread and from the
  // capture callback.
  device.as<ID3D11Multithread>()->SetMultithreadProtected(TRUE);
  return device;
}

wgd3d::IDirect3DDevice WrapDevice(const winrt::com_ptr<ID3D11Device>& device) {
  winrt::com_ptr<::IInspectable> inspectable;
  winrt::check_hresult(CreateDirect3D11DeviceFromDXGIDevice(
      device.as<IDXGIDevice>().get(), inspectable.put()));
  return inspectable.as<wgd3d::IDirect3DDevice>();
}

wgc::GraphicsCaptureItem CreateItem(HWND window, HMONITOR monitor) {
  const auto interop =
      winrt::get_activation_factory<wgc::GraphicsCaptureItem,
                                    IGraphicsCaptureItemInterop>();
  wgc::GraphicsCaptureItem item{nullptr};
  if (window != nullptr) {
    winrt::check_hresult(interop->CreateForWindow(
        window, __uuidof(CaptureItemAbi), winrt::put_abi(item)));
  } else {
    winrt::check_hresult(interop->CreateForMonitor(
        monitor, __uuidof(CaptureItemAbi), winrt::put_abi(item)));
  }
  return item;
}

// Ignores the corners. Stops at the first visible pixel, so ordinary screens
// cost almost nothing.
bool IsBlack(UINT width, UINT height, UINT stride, const BYTE* pixels) {
  for (UINT y = 0; y < height; ++y) {
    const BYTE* row = pixels + static_cast<size_t>(y) * stride;
    const UINT skipped =
        y < kCornerSize || y + kCornerSize >= height ? kCornerSize : 0;
    for (UINT x = skipped; x + skipped < width; ++x) {
      const BYTE* pixel = row + static_cast<size_t>(x) * 4;
      if (pixel[0] > kMaxBlack || pixel[1] > kMaxBlack ||
          pixel[2] > kMaxBlack) {
        return false;
      }
    }
  }
  return true;
}

// Averages the green channel, which is close to the brightness.
GrayImage ShrinkToGray(UINT width, UINT height, UINT stride,
                       const BYTE* pixels) {
  const UINT scale =
      std::max({1u, (width + kMaxGrayWidth - 1) / kMaxGrayWidth,
                (height + kMaxGrayHeight - 1) / kMaxGrayHeight});
  const UINT gray_width = width / scale;
  const UINT gray_height = height / scale;
  GrayImage gray;
  gray.width = gray_width;
  gray.height = gray_height;
  gray.scale = scale;
  gray.pixels.reserve(static_cast<size_t>(gray_width) * gray_height);
  for (UINT y = 0; y < gray_height; ++y) {
    for (UINT x = 0; x < gray_width; ++x) {
      UINT sum = 0;
      for (UINT row = 0; row < scale; ++row) {
        const BYTE* pixel =
            pixels + (static_cast<size_t>(y) * scale + row) * stride +
            static_cast<size_t>(x) * scale * 4;
        for (UINT column = 0; column < scale; ++column) {
          sum += pixel[static_cast<size_t>(column) * 4 + 1];
        }
      }
      gray.pixels.push_back(static_cast<std::uint8_t>(sum / (scale * scale)));
    }
  }
  return gray;
}

}  // namespace

std::vector<std::uint8_t> EncodeJpeg(UINT width, UINT height, UINT stride,
                                     BYTE* pixels) {
  auto factory = winrt::create_instance<IWICImagingFactory>(
      CLSID_WICImagingFactory, CLSCTX_INPROC_SERVER);

  winrt::com_ptr<IWICBitmap> bitmap;
  winrt::check_hresult(factory->CreateBitmapFromMemory(
      width, height, GUID_WICPixelFormat32bppBGR, stride, stride * height,
      pixels, bitmap.put()));
  winrt::com_ptr<IWICBitmapSource> source;
  winrt::check_hresult(WICConvertBitmapSource(GUID_WICPixelFormat24bppBGR,
                                              bitmap.get(), source.put()));

  winrt::com_ptr<IStream> stream;
  winrt::check_hresult(CreateStreamOnHGlobal(nullptr, TRUE, stream.put()));
  winrt::com_ptr<IWICBitmapEncoder> encoder;
  winrt::check_hresult(factory->CreateEncoder(GUID_ContainerFormatJpeg,
                                              nullptr, encoder.put()));
  winrt::check_hresult(
      encoder->Initialize(stream.get(), WICBitmapEncoderNoCache));

  winrt::com_ptr<IWICBitmapFrameEncode> frame;
  winrt::com_ptr<IPropertyBag2> options;
  winrt::check_hresult(encoder->CreateNewFrame(frame.put(), options.put()));
  wchar_t quality_name[] = L"ImageQuality";
  PROPBAG2 quality_option{};
  quality_option.pstrName = quality_name;
  VARIANT quality{};
  quality.vt = VT_R4;
  quality.fltVal = kJpegQuality;
  winrt::check_hresult(options->Write(1, &quality_option, &quality));
  winrt::check_hresult(frame->Initialize(options.get()));
  winrt::check_hresult(frame->SetSize(width, height));
  WICPixelFormatGUID format = GUID_WICPixelFormat24bppBGR;
  winrt::check_hresult(frame->SetPixelFormat(&format));
  winrt::check_hresult(frame->WriteSource(source.get(), nullptr));
  winrt::check_hresult(frame->Commit());
  winrt::check_hresult(encoder->Commit());

  STATSTG stat{};
  winrt::check_hresult(stream->Stat(&stat, STATFLAG_NONAME));
  std::vector<std::uint8_t> bytes(static_cast<size_t>(stat.cbSize.QuadPart));
  winrt::check_hresult(stream->Seek({}, STREAM_SEEK_SET, nullptr));
  ULONG read = 0;
  winrt::check_hresult(
      stream->Read(bytes.data(), static_cast<ULONG>(bytes.size()), &read));
  bytes.resize(read);
  return bytes;
}

namespace {

CaptureRegion ClampRegion(const std::optional<CaptureRegion>& region,
                          std::int64_t width, std::int64_t height) {
  if (!region) {
    return {0, 0, width, height};
  }
  const auto left = std::clamp<std::int64_t>(region->x, 0, width);
  const auto top = std::clamp<std::int64_t>(region->y, 0, height);
  const auto right =
      std::clamp<std::int64_t>(region->x + region->width, left, width);
  const auto bottom =
      std::clamp<std::int64_t>(region->y + region->height, top, height);
  return {left, top, right - left, bottom - top};
}

BOOL CALLBACK GrowToMonitor(HMONITOR monitor, HDC, LPRECT, LPARAM parameter) {
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (GetMonitorInfoW(monitor, &info)) {
    auto* size =
        reinterpret_cast<winrt::Windows::Graphics::SizeInt32*>(parameter);
    size->Width = std::max<std::int32_t>(
        size->Width, info.rcMonitor.right - info.rcMonitor.left);
    size->Height = std::max<std::int32_t>(
        size->Height, info.rcMonitor.bottom - info.rcMonitor.top);
  }
  return TRUE;
}

struct ClientArea {
  // Position inside the captured image.
  CaptureRegion crop;
  // Position on the screen in physical pixels.
  RECT screen{};
};

// The captured image of a window also contains its title bar and borders.
std::optional<ClientArea> FindClientArea(HWND window, std::int64_t width,
                                         std::int64_t height) {
  RECT frame{};
  RECT client{};
  POINT origin{};
  if (IsIconic(window) ||
      FAILED(DwmGetWindowAttribute(window, DWMWA_EXTENDED_FRAME_BOUNDS, &frame,
                                   sizeof(frame))) ||
      !GetClientRect(window, &client) || !ClientToScreen(window, &origin)) {
    return std::nullopt;
  }
  RECT outer{};
  if (IsZoomed(window) && GetWindowRect(window, &outer) &&
      outer.left < frame.left && origin.y > frame.top) {
    // The borders of a maximized window hang over the screen edges. With a
    // system title bar, measured images start at the top of that hidden part
    // and one visible border to the left of the frame bounds. Windows that draw
    // their own title bar start at the frame bounds.
    UINT border = 1;
    DwmGetWindowAttribute(window, kVisibleFrameBorderThickness, &border,
                          sizeof(border));
    frame.left -= static_cast<LONG>(border);
    frame.top = outer.top;
  }
  const CaptureRegion wanted{origin.x - frame.left, origin.y - frame.top,
                             client.right, client.bottom};
  const auto crop = ClampRegion(wanted, width, height);
  if (crop.width == 0 || crop.height == 0) {
    return std::nullopt;
  }
  return ClientArea{crop,
                    {origin.x, origin.y, origin.x + client.right,
                     origin.y + client.bottom}};
}

}  // namespace

struct CaptureSession::State {
  winrt::com_ptr<ID3D11Device> device;
  winrt::com_ptr<ID3D11DeviceContext> context;
  wgd3d::IDirect3DDevice winrt_device{nullptr};
  wgc::GraphicsCaptureItem item{nullptr};
  wgc::Direct3D11CaptureFramePool pool{nullptr};
  wgc::GraphicsCaptureSession session{nullptr};
  winrt::event_token frame_token{};
  winrt::event_token closed_token{};
  std::atomic<bool> closed{false};

  mutable std::mutex mutex;
  // Guarded by |mutex|.
  winrt::com_ptr<ID3D11Texture2D> latest;
  winrt::Windows::Graphics::SizeInt32 pool_size{};
  UINT width = 0;
  UINT height = 0;
  std::int64_t frame_id = 0;

  // Copies every frame out of the pool. Holding pool buffers instead would make
  // Windows drop newer frames and leave a stale image on a screen that has
  // stopped changing.
  void StoreNextFrame(const wgc::Direct3D11CaptureFramePool& sender) {
    const auto frame = sender.TryGetNextFrame();
    if (!frame) {
      return;
    }
    const auto size = frame.ContentSize();
    winrt::com_ptr<ID3D11Texture2D> texture;
    winrt::check_hresult(
        frame.Surface().as<IDirect3DDxgiInterfaceAccess>()->GetInterface(
            winrt::guid_of<ID3D11Texture2D>(), texture.put_void()));
    D3D11_TEXTURE2D_DESC desc{};
    texture->GetDesc(&desc);

    const std::lock_guard<std::mutex> lock(mutex);
    const UINT new_width =
        std::min(desc.Width, static_cast<UINT>(std::max(size.Width, 0)));
    const UINT new_height =
        std::min(desc.Height, static_cast<UINT>(std::max(size.Height, 0)));
    if (new_width > 0 && new_height > 0) {
      if (!latest || width != new_width || height != new_height) {
        desc.Width = new_width;
        desc.Height = new_height;
        desc.MipLevels = 1;
        desc.ArraySize = 1;
        desc.Usage = D3D11_USAGE_DEFAULT;
        // Broadcasting draws the texture.
        desc.BindFlags = D3D11_BIND_SHADER_RESOURCE;
        desc.CPUAccessFlags = 0;
        desc.MiscFlags = 0;
        winrt::com_ptr<ID3D11Texture2D> copy;
        winrt::check_hresult(
            device->CreateTexture2D(&desc, nullptr, copy.put()));
        latest = copy;
        width = new_width;
        height = new_height;
      }
      const D3D11_BOX box{0, 0, 0, new_width, new_height, 1};
      context->CopySubresourceRegion(latest.get(), 0, 0, 0, 0, texture.get(),
                                     0, &box);
      ++frame_id;
    }
    frame.Close();

    if (size.Width > pool_size.Width || size.Height > pool_size.Height) {
      pool_size = {std::max(size.Width, pool_size.Width),
                   std::max(size.Height, pool_size.Height)};
      sender.Recreate(winrt_device, kPixelFormat, kFrameBuffers, pool_size);
    }
  }
};

bool CaptureSession::IsSupported() {
  return wgc::GraphicsCaptureSession::IsSupported();
}

CaptureSession::CaptureSession(HWND window, HMONITOR monitor,
                               std::int64_t last_frame_id, bool show_cursor)
    : window_(window), monitor_(monitor), state_(std::make_shared<State>()) {
  state_->frame_id = last_frame_id;
  state_->device = CreateDevice();
  state_->device->GetImmediateContext(state_->context.put());
  state_->winrt_device = WrapDevice(state_->device);
  state_->item = CreateItem(window, monitor);
  state_->pool_size = state_->item.Size();
  if (window != nullptr) {
    // A frame larger than the pool is cut off, and a window that stops changing
    // after it grew sends no complete frame later. Leave room for growth.
    EnumDisplayMonitors(nullptr, nullptr, GrowToMonitor,
                        reinterpret_cast<LPARAM>(&state_->pool_size));
    // Maximized windows are slightly larger than their monitor.
    state_->pool_size.Width += kMaximizedOverhang;
    state_->pool_size.Height += kMaximizedOverhang;
  }
  state_->pool = wgc::Direct3D11CaptureFramePool::CreateFreeThreaded(
      state_->winrt_device, kPixelFormat, kFrameBuffers, state_->pool_size);
  state_->session = state_->pool.CreateCaptureSession(state_->item);

  // The mouse pointer would hide text. The property needs Windows 10 2004.
  if (!show_cursor &&
      winrt::Windows::Foundation::Metadata::ApiInformation::IsPropertyPresent(
          L"Windows.Graphics.Capture.GraphicsCaptureSession",
          L"IsCursorCaptureEnabled")) {
    state_->session.IsCursorCaptureEnabled(false);
  }

  const std::weak_ptr<State> weak_state = state_;
  state_->closed_token =
      state_->item.Closed([weak_state](const auto&, const auto&) {
        if (const auto state = weak_state.lock()) {
          state->closed = true;
        }
      });
  state_->frame_token = state_->pool.FrameArrived(
      [weak_state](const wgc::Direct3D11CaptureFramePool& sender,
                   const auto&) {
        const auto state = weak_state.lock();
        if (!state) {
          return;
        }
        try {
          state->StoreNextFrame(sender);
        } catch (...) {
          // The pool was closed by Stop or the device was lost. Either way the
          // frame is skipped; a lost device is reported by ReadFrame.
        }
      });
  state_->session.StartCapture();
}

CaptureSession::~CaptureSession() {
  try {
    if (state_->pool) {
      state_->pool.FrameArrived(state_->frame_token);
    }
    if (state_->item) {
      state_->item.Closed(state_->closed_token);
    }
    if (state_->session) {
      state_->session.Close();
    }
    if (state_->pool) {
      state_->pool.Close();
    }
  } catch (...) {
    // Destruction must finish even if the target is already gone.
  }
}

bool CaptureSession::IsTargetClosed() const {
  return state_->closed || (window_ != nullptr && !IsWindow(window_));
}

bool CaptureSession::IsTargetProtected() const {
  DWORD affinity = WDA_NONE;
  return window_ != nullptr && GetWindowDisplayAffinity(window_, &affinity) &&
         affinity != WDA_NONE;
}

std::int64_t CaptureSession::last_frame_id() const {
  const std::lock_guard<std::mutex> lock(state_->mutex);
  return state_->frame_id;
}

ID3D11Device* CaptureSession::device() const { return state_->device.get(); }

bool CaptureSession::UseLatestFrame(const FrameUser& use) const {
  winrt::check_hresult(state_->device->GetDeviceRemovedReason());
  const std::lock_guard<std::mutex> lock(state_->mutex);
  if (!state_->latest) {
    return false;
  }
  CaptureRegion area{0, 0, state_->width, state_->height};
  if (window_ != nullptr) {
    const auto client = FindClientArea(window_, state_->width, state_->height);
    if (!client) {
      return false;
    }
    area = client->crop;
  }
  use(state_->latest.get(), area);
  return true;
}

std::optional<CapturedImage> CaptureSession::ReadFrame(
    std::int64_t after_frame_id, const std::optional<CaptureRegion>& region,
    bool encode_jpeg) {
  winrt::check_hresult(state_->device->GetDeviceRemovedReason());

  CapturedImage image;
  winrt::com_ptr<ID3D11Texture2D> staging;
  {
    const std::lock_guard<std::mutex> lock(state_->mutex);
    if (!state_->latest || state_->frame_id <= after_frame_id) {
      return std::nullopt;
    }
    image.frame_id = state_->frame_id;
    CaptureRegion area{0, 0, state_->width, state_->height};
    if (window_ != nullptr) {
      const auto client =
          FindClientArea(window_, state_->width, state_->height);
      if (!client) {
        return std::nullopt;
      }
      area = client->crop;
      image.client_bounds = client->screen;
    }
    // The image of a maximized window can miss its last rows. Keep the full
    // client size so that coordinates still map one to one.
    image.frame_width = window_ == nullptr
                            ? area.width
                            : image.client_bounds.right -
                                  image.client_bounds.left;
    image.frame_height = window_ == nullptr
                             ? area.height
                             : image.client_bounds.bottom -
                                   image.client_bounds.top;
    image.region = ClampRegion(region, area.width, area.height);
    if (image.region.width == 0 || image.region.height == 0) {
      return image;
    }

    D3D11_TEXTURE2D_DESC desc{};
    state_->latest->GetDesc(&desc);
    desc.Width = static_cast<UINT>(image.region.width);
    desc.Height = static_cast<UINT>(image.region.height);
    desc.Usage = D3D11_USAGE_STAGING;
    desc.BindFlags = 0;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    winrt::check_hresult(
        state_->device->CreateTexture2D(&desc, nullptr, staging.put()));
    const D3D11_BOX box{
        static_cast<UINT>(area.x + image.region.x),
        static_cast<UINT>(area.y + image.region.y),
        0,
        static_cast<UINT>(area.x + image.region.x + image.region.width),
        static_cast<UINT>(area.y + image.region.y + image.region.height),
        1};
    state_->context->CopySubresourceRegion(staging.get(), 0, 0, 0, 0,
                                           state_->latest.get(), 0, &box);
  }

  D3D11_MAPPED_SUBRESOURCE mapped{};
  winrt::check_hresult(
      state_->context->Map(staging.get(), 0, D3D11_MAP_READ, 0, &mapped));
  try {
    const UINT width = static_cast<UINT>(image.region.width);
    const UINT height = static_cast<UINT>(image.region.height);
    BYTE* pixels = static_cast<BYTE*>(mapped.pData);
    image.gray = ShrinkToGray(width, height, mapped.RowPitch, pixels);
    if (encode_jpeg) {
      image.black = IsBlack(width, height, mapped.RowPitch, pixels);
      image.jpeg = EncodeJpeg(width, height, mapped.RowPitch, pixels);
    }
  } catch (...) {
    state_->context->Unmap(staging.get(), 0);
    throw;
  }
  state_->context->Unmap(staging.get(), 0);
  return image;
}

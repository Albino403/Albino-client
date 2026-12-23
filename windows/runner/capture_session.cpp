#include "capture_session.h"

#include <d3d11_4.h>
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
constexpr float kJpegQuality = 0.92f;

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
        desc.BindFlags = 0;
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

    if (size.Width > 0 && size.Height > 0 &&
        (size.Width != pool_size.Width || size.Height != pool_size.Height)) {
      pool_size = size;
      sender.Recreate(winrt_device, kPixelFormat, kFrameBuffers, size);
    }
  }
};

bool CaptureSession::IsSupported() {
  return wgc::GraphicsCaptureSession::IsSupported();
}

CaptureSession::CaptureSession(HWND window, HMONITOR monitor,
                               std::int64_t last_frame_id)
    : window_(window), monitor_(monitor), state_(std::make_shared<State>()) {
  state_->frame_id = last_frame_id;
  state_->device = CreateDevice();
  state_->device->GetImmediateContext(state_->context.put());
  state_->winrt_device = WrapDevice(state_->device);
  state_->item = CreateItem(window, monitor);
  state_->pool_size = state_->item.Size();
  state_->pool = wgc::Direct3D11CaptureFramePool::CreateFreeThreaded(
      state_->winrt_device, kPixelFormat, kFrameBuffers, state_->pool_size);
  state_->session = state_->pool.CreateCaptureSession(state_->item);

  // The mouse pointer would hide text. The property needs Windows 10 2004.
  if (winrt::Windows::Foundation::Metadata::ApiInformation::IsPropertyPresent(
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

std::int64_t CaptureSession::last_frame_id() const {
  const std::lock_guard<std::mutex> lock(state_->mutex);
  return state_->frame_id;
}

std::optional<CapturedImage> CaptureSession::ReadFrame(
    std::int64_t after_frame_id, const std::optional<CaptureRegion>& region) {
  winrt::check_hresult(state_->device->GetDeviceRemovedReason());

  CapturedImage image;
  winrt::com_ptr<ID3D11Texture2D> staging;
  {
    const std::lock_guard<std::mutex> lock(state_->mutex);
    if (!state_->latest || state_->frame_id <= after_frame_id) {
      return std::nullopt;
    }
    image.frame_id = state_->frame_id;
    image.frame_width = state_->width;
    image.frame_height = state_->height;
    image.region = ClampRegion(region, state_->width, state_->height);
    if (image.region.width == 0 || image.region.height == 0) {
      return image;
    }

    D3D11_TEXTURE2D_DESC desc{};
    state_->latest->GetDesc(&desc);
    desc.Width = static_cast<UINT>(image.region.width);
    desc.Height = static_cast<UINT>(image.region.height);
    desc.Usage = D3D11_USAGE_STAGING;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    winrt::check_hresult(
        state_->device->CreateTexture2D(&desc, nullptr, staging.put()));
    const D3D11_BOX box{
        static_cast<UINT>(image.region.x),
        static_cast<UINT>(image.region.y),
        0,
        static_cast<UINT>(image.region.x + image.region.width),
        static_cast<UINT>(image.region.y + image.region.height),
        1};
    state_->context->CopySubresourceRegion(staging.get(), 0, 0, 0, 0,
                                           state_->latest.get(), 0, &box);
  }

  D3D11_MAPPED_SUBRESOURCE mapped{};
  winrt::check_hresult(
      state_->context->Map(staging.get(), 0, D3D11_MAP_READ, 0, &mapped));
  try {
    image.jpeg = EncodeJpeg(static_cast<UINT>(image.region.width),
                            static_cast<UINT>(image.region.height),
                            mapped.RowPitch, static_cast<BYTE*>(mapped.pData));
  } catch (...) {
    state_->context->Unmap(staging.get(), 0);
    throw;
  }
  state_->context->Unmap(staging.get(), 0);
  return image;
}

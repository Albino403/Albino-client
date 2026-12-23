#ifndef RUNNER_CAPTURE_SESSION_H_
#define RUNNER_CAPTURE_SESSION_H_

#include <Windows.h>

#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <vector>

struct CaptureRegion {
  std::int64_t x = 0;
  std::int64_t y = 0;
  std::int64_t width = 0;
  std::int64_t height = 0;
};

struct ID3D11Device;
struct ID3D11Texture2D;

// A shrunk image that is only used to follow moving text.
struct GrayImage {
  std::int64_t width = 0;
  std::int64_t height = 0;
  // Captured pixels per gray pixel in both directions.
  std::int64_t scale = 1;
  std::vector<std::uint8_t> pixels;
};

struct CapturedImage {
  std::int64_t frame_id = 0;
  // Windows are cropped to their client area, the same area the overlay covers.
  std::int64_t frame_width = 0;
  std::int64_t frame_height = 0;
  CaptureRegion region;
  // Screen position of the client area. Only set for window captures.
  RECT client_bounds{};
  // Whether every pixel is black, as in a protected video.
  bool black = false;
  // Empty when only the gray image was requested.
  std::vector<std::uint8_t> jpeg;
  // Shows |region|. Has no pixels when the region is too narrow to shrink.
  GrayImage gray;
};

std::vector<std::uint8_t> EncodeJpeg(UINT width, UINT height, UINT stride,
                                     BYTE* pixels);

// Captures one window or monitor. Methods throw winrt::hresult_error when a
// Windows API fails.
class CaptureSession {
 public:
  static bool IsSupported();

  CaptureSession(HWND window, HMONITOR monitor, std::int64_t last_frame_id,
                 bool show_cursor = false);
  ~CaptureSession();

  CaptureSession(const CaptureSession&) = delete;
  CaptureSession& operator=(const CaptureSession&) = delete;

  HWND window() const { return window_; }
  HMONITOR monitor() const { return monitor_; }

  // True once the target window or monitor no longer exists.
  bool IsTargetClosed() const;

  // True while the target window forbids being captured.
  bool IsTargetProtected() const;

  std::int64_t last_frame_id() const;

  ID3D11Device* device() const;

  // Lends the newest frame as a GPU texture together with the part that
  // ReadFrame would return. No new frame is stored while |use| runs, so it may
  // use the device's immediate context. Returns false without calling |use|
  // when there is no frame or the window is minimized.
  using FrameUser =
      std::function<void(ID3D11Texture2D* texture, const CaptureRegion& area)>;
  bool UseLatestFrame(const FrameUser& use) const;

  // Encodes the newest frame, limited to |region| when it is given. Returns
  // nullopt when there is no frame newer than |after_frame_id| or the window is
  // minimized. The returned region is empty when |region| lies outside the
  // frame. Without |encode_jpeg| only the gray image is filled.
  std::optional<CapturedImage> ReadFrame(
      std::int64_t after_frame_id, const std::optional<CaptureRegion>& region,
      bool encode_jpeg = true);

 private:
  struct State;

  HWND window_;
  HMONITOR monitor_;
  // Shared with the capture callback, which runs on a worker thread and may
  // still be running while the session is being destroyed.
  std::shared_ptr<State> state_;
};

#endif  // RUNNER_CAPTURE_SESSION_H_

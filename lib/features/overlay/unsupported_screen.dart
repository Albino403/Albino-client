/// Why a running translation may show nothing. It ends when the screen changes.
enum UnsupportedScreen {
  /// The target draws straight to the display, above the overlay.
  exclusiveFullscreen,

  /// Every captured frame is black, as with a protected video.
  black,
}

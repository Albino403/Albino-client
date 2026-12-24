cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "audio_handler.cpp"
  "audio_session.cpp"
  "caption_handler.cpp"
  "capture_session.cpp"
  "capture_session_handler.cpp"
  "capture_target_handler.cpp"
  "control_window.cpp"
  "flutter_window.cpp"
  "flutter_control_window.cpp"
  "hotkey_handler.cpp"
  "main.cpp"
  "native_channel.cpp"
  "natural_voice.cpp"
  "overlay_handler.cpp"
  "overlay_renderer.cpp"
  "platform_handler.cpp"
  "server_token_handler.cpp"
  "speech_handler.cpp"
  "speech_synthesizer.cpp"
  "stream_audio.cpp"
  "stream_compositor.cpp"
  "stream_encoder.cpp"
  "stream_handler.cpp"
  "stream_output.cpp"
  "stream_session.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# C++/WinRT includes the experimental coroutine header in C++17 mode, which
# newer MSVC versions reject unless this is defined.
target_compile_definitions(${BINARY_NAME} PRIVATE "_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app ffmpeg onnxruntime)
target_link_libraries(${BINARY_NAME} PRIVATE
  "d2d1.lib"
  "d3d11.lib"
  "dwmapi.lib"
  "dwrite.lib"
  "shcore.lib"
  "windowsapp.lib"
  "winmm.lib"
  "windowscodecs.lib"
)
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

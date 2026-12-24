# ONNX Runtime for the natural speech voice. See docs/SPEECH.md.
#
# The official build is downloaded once per build folder and is not kept in the
# repository. The hash pins the exact file.
set(ONNXRUNTIME_VERSION "1.32.0")
set(ONNXRUNTIME_NAME "onnxruntime-win-x64-${ONNXRUNTIME_VERSION}")
set(ONNXRUNTIME_SHA256
  "aaa1d04fcf86bd31e84b90bc0cbde80e632bd0720dcc5d8ba05c4fe45c09d127")
set(ONNXRUNTIME_URL
  "https://github.com/microsoft/onnxruntime/releases/download/v${ONNXRUNTIME_VERSION}/${ONNXRUNTIME_NAME}.zip")

set(ONNXRUNTIME_ARCHIVE
  "${CMAKE_BINARY_DIR}/onnxruntime/${ONNXRUNTIME_NAME}.zip")
set(ONNXRUNTIME_DIR "${CMAKE_BINARY_DIR}/onnxruntime/${ONNXRUNTIME_NAME}")

if(NOT EXISTS "${ONNXRUNTIME_DIR}/complete")
  message(STATUS "Downloading ${ONNXRUNTIME_NAME}")
  file(DOWNLOAD "${ONNXRUNTIME_URL}" "${ONNXRUNTIME_ARCHIVE}"
    EXPECTED_HASH "SHA256=${ONNXRUNTIME_SHA256}"
    TLS_VERIFY ON)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar xf "${ONNXRUNTIME_ARCHIVE}"
    WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/onnxruntime"
    RESULT_VARIABLE ONNXRUNTIME_EXTRACT_RESULT)
  if(NOT ONNXRUNTIME_EXTRACT_RESULT EQUAL 0)
    message(FATAL_ERROR "Cannot extract ${ONNXRUNTIME_ARCHIVE}")
  endif()
  file(WRITE "${ONNXRUNTIME_DIR}/complete" "")
endif()

# Only the headers are used at build time. The DLL is loaded when the voice is
# first used, so that the app also starts without it.
add_library(onnxruntime INTERFACE)
target_include_directories(onnxruntime SYSTEM INTERFACE
  "${ONNXRUNTIME_DIR}/include")
target_compile_definitions(onnxruntime INTERFACE "ORT_API_MANUAL_INIT")

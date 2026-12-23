# FFmpeg for broadcasting. See docs/BROADCAST.md.
#
# The LGPL shared build is downloaded once per build folder and is not kept in
# the repository. The hash pins the exact file.
set(FFMPEG_TAG "autobuild-2026-11-30-12-45")
set(FFMPEG_NAME "ffmpeg-n8.1.3-1018-g945159fc5b-win64-lgpl-shared-8.1")
set(FFMPEG_SHA256
  "ee25bbe9f737686b2184ff119cada3f3db3371e73d9a5839c63feaee84537d4e")
set(FFMPEG_URL
  "https://github.com/BtbN/FFmpeg-Builds/releases/download/${FFMPEG_TAG}/${FFMPEG_NAME}.zip")

set(FFMPEG_ARCHIVE "${CMAKE_BINARY_DIR}/ffmpeg/${FFMPEG_NAME}.zip")
set(FFMPEG_DIR "${CMAKE_BINARY_DIR}/ffmpeg/${FFMPEG_NAME}")

if(NOT EXISTS "${FFMPEG_DIR}/complete")
  message(STATUS "Downloading ${FFMPEG_NAME}")
  file(DOWNLOAD "${FFMPEG_URL}" "${FFMPEG_ARCHIVE}"
    EXPECTED_HASH "SHA256=${FFMPEG_SHA256}"
    TLS_VERIFY ON)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar xf "${FFMPEG_ARCHIVE}"
    WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/ffmpeg"
    RESULT_VARIABLE FFMPEG_EXTRACT_RESULT)
  if(NOT FFMPEG_EXTRACT_RESULT EQUAL 0)
    message(FATAL_ERROR "Cannot extract ${FFMPEG_ARCHIVE}")
  endif()
  file(WRITE "${FFMPEG_DIR}/complete" "")
endif()

# Loaded on the first broadcast, so that the app starts as fast as before and
# also without them. The libraries in the archive do not support that, so new
# ones are made from their definitions. swresample is only needed by avcodec.
add_library(ffmpeg INTERFACE)
target_include_directories(ffmpeg INTERFACE "${FFMPEG_DIR}/include")
target_link_libraries(ffmpeg INTERFACE "delayimp.lib")
foreach(FFMPEG_DLL avcodec-62 avformat-62 avutil-60 swscale-9)
  set(FFMPEG_LIBRARY "${FFMPEG_DIR}/${FFMPEG_DLL}.lib")
  if(NOT EXISTS "${FFMPEG_LIBRARY}")
    execute_process(
      COMMAND "${CMAKE_AR}" /nologo /machine:x64
        "/def:${FFMPEG_DIR}/lib/${FFMPEG_DLL}.def"
        "/name:${FFMPEG_DLL}.dll" "/out:${FFMPEG_LIBRARY}"
      OUTPUT_QUIET
      RESULT_VARIABLE FFMPEG_LIBRARY_RESULT)
    if(NOT FFMPEG_LIBRARY_RESULT EQUAL 0)
      message(FATAL_ERROR "Cannot create ${FFMPEG_LIBRARY}")
    endif()
  endif()
  target_link_libraries(ffmpeg INTERFACE "${FFMPEG_LIBRARY}")
  target_link_options(ffmpeg INTERFACE "/DELAYLOAD:${FFMPEG_DLL}.dll")
endforeach()

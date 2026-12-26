#!/bin/bash
# ONNX Runtime for the natural speech voice. See docs/SPEECH.md.
#
# The official build is downloaded once and is not kept in the repository. The
# hash pins the exact file. Run by the build phases of the Runner target:
#   onnxruntime.sh fetch   downloads and unpacks it for the compiler
#   onnxruntime.sh embed   copies the library and its licenses into the app
set -euo pipefail

# The newest version with a build for Intel Macs.
VERSION="1.23.2"
NAME="onnxruntime-osx-universal2-${VERSION}"
SHA256="49ae8e3a66ccb18d98ad3fe7f5906b6d7887df8a5edd40f49eb2b14e20885809"
URL="https://github.com/microsoft/onnxruntime/releases/download/v${VERSION}/${NAME}.tgz"
# Ignored by Git and emptied by `flutter clean`.
ROOT="${PROJECT_DIR:?}/Flutter/ephemeral/onnxruntime"

case "${1:-}" in
  fetch)
    if [[ -f "${ROOT}/complete-${VERSION}" ]]; then exit 0; fi
    echo "Downloading ${NAME}"
    mkdir -p "${ROOT}"
    curl --fail --silent --show-error --location --retry 3 --proto '=https' \
      --output "${ROOT}/${NAME}.tgz" "${URL}"
    echo "${SHA256}  ${ROOT}/${NAME}.tgz" | shasum -a 256 --check --quiet
    # The archive has everything in "./<name>/".
    tar -xzf "${ROOT}/${NAME}.tgz" -C "${ROOT}" --strip-components 2
    touch "${ROOT}/complete-${VERSION}"
    ;;
  embed)
    LIBRARY="${TARGET_BUILD_DIR:?}/${FRAMEWORKS_FOLDER_PATH:?}/libonnxruntime.dylib"
    LICENSES="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}/licenses/onnxruntime"
    mkdir -p "$(dirname "${LIBRARY}")" "${LICENSES}"
    cp -f "${ROOT}/lib/libonnxruntime.${VERSION}.dylib" "${LIBRARY}"
    codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "${LIBRARY}"
    cp -f "${ROOT}/LICENSE" "${ROOT}/ThirdPartyNotices.txt" \
      "${PROJECT_DIR}/onnxruntime/NOTICE.txt" "${LICENSES}/"
    ;;
  *)
    echo "usage: onnxruntime.sh fetch|embed" >&2
    exit 64
    ;;
esac

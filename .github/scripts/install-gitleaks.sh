#!/usr/bin/env bash
# Install the pinned gitleaks release only after its SHA-256 matches both:
#   1. the digest reviewed in this script, and
#   2. the official checksum asset for that exact release.
# A missing checksum entry or any mismatch exits non-zero before tar runs.
#
# Version: 8.21.2 (same release previously installed by CI)
# Official checksum asset:
#   https://github.com/gitleaks/gitleaks/releases/download/v8.21.2/gitleaks_8.21.2_checksums.txt
# Release asset list checked 2026-12-01: checksums.txt plus platform archives.
# That release does not publish a signature asset.
set -euo pipefail

GITLEAKS_VERSION="8.21.2"
ARCHIVE="gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
# SHA-256 of gitleaks_8.21.2_linux_x64.tar.gz from the official checksum asset above.
EXPECTED_SHA256="5bc41815076e6ed6ef8fbecc9d9b75bcae31f39029ceb55da08086315316e3ba"
RELEASE_BASE="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}"
INSTALL_DIR="${GITLEAKS_INSTALL_DIR:-/usr/local/bin}"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

archive_path="${tmpdir}/${ARCHIVE}"
checksums_path="${tmpdir}/gitleaks_${GITLEAKS_VERSION}_checksums.txt"

curl -fsSL --retry 3 --retry-delay 2 -o "$archive_path" "${RELEASE_BASE}/${ARCHIVE}"
curl -fsSL --retry 3 --retry-delay 2 -o "$checksums_path" "${RELEASE_BASE}/gitleaks_${GITLEAKS_VERSION}_checksums.txt"

if ! published="$(
  awk -v archive="$ARCHIVE" '
    {
      sub(/\r$/, "")
    }
    $2 == archive {
      print $1
      found++
    }
    END {
      if (found != 1) {
        exit 1
      }
    }
  ' "$checksums_path"
)"; then
  echo "Official checksum file has no unique entry for ${ARCHIVE}. Refusing to install gitleaks." >&2
  exit 1
fi

if ! printf '%s' "$published" | grep -Eq '^[0-9a-f]{64}$'; then
  echo "Official checksum entry for ${ARCHIVE} is not a SHA-256 digest. Refusing to install gitleaks." >&2
  exit 1
fi

if [ "$published" != "$EXPECTED_SHA256" ]; then
  echo "Pinned SHA-256 does not match the official checksum file for ${ARCHIVE}." >&2
  echo "pinned:    ${EXPECTED_SHA256}" >&2
  echo "published: ${published}" >&2
  echo "Refusing to install gitleaks." >&2
  exit 1
fi

if ! echo "${EXPECTED_SHA256}  ${archive_path}" | sha256sum --check --strict; then
  echo "SHA-256 mismatch for ${ARCHIVE}. Refusing to extract." >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
if [ "$INSTALL_DIR" = "/usr/local/bin" ]; then
  sudo tar -xzf "$archive_path" -C "$INSTALL_DIR" gitleaks
else
  tar -xzf "$archive_path" -C "$INSTALL_DIR" gitleaks
fi

installed="$("${INSTALL_DIR}/gitleaks" version)"
case "$installed" in
  *"${GITLEAKS_VERSION}"*)
    echo "Installed gitleaks ${installed}"
    ;;
  *)
    echo "Installed gitleaks version does not match ${GITLEAKS_VERSION}: ${installed}" >&2
    exit 1
    ;;
esac

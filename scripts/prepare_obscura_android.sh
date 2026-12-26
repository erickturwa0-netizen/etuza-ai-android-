#!/usr/bin/env bash
# Prepare and build the experimental embedded Obscura engine for Android ARM64.
# Upstream revision and external V8 artifacts are deliberately pinned.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CRATE="$ROOT/rust/etuza_obscura"
UPSTREAM="$ROOT/rust/obscura-upstream"
CACHE="${RUNNER_TEMP:-$ROOT/.build-cache}/etuza-obscura"
NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"

if [[ -z "$NDK" || ! -d "$NDK/toolchains/llvm/prebuilt/linux-x86_64" ]]; then
  echo "Android NDK (r27c) is required in ANDROID_NDK_HOME." >&2
  exit 1
fi

if [[ ! -d "$UPSTREAM/.git" ]]; then
  git clone https://github.com/h4ckf0r0day/obscura.git "$UPSTREAM"
fi
git -C "$UPSTREAM" fetch --depth 1 origin 8534b401898ed17b62f69bdc3d5eb186bffb0d60
git -C "$UPSTREAM" checkout --detach 8534b401898ed17b62f69bdc3d5eb186bffb0d60
test "$(git -C "$UPSTREAM" rev-parse HEAD)" = "8534b401898ed17b62f69bdc3d5eb186bffb0d60"

mkdir -p "$CACHE/v8/150.4.0" "$CRATE/obscura-patches"
V8="$CACHE/v8/150.4.0"
ANDROID_BASE="https://github.com/aidant/rusty_v8/releases/download/v150.4.0"
HOST_BASE="https://github.com/denoland/rusty_v8/releases/download/v150.4.0"
ANDROID_ARCHIVE="librusty_v8_simdutf_release_aarch64-linux-android.a.gz"
HOST_ARCHIVE="librusty_v8_simdutf_release_x86_64-unknown-linux-gnu.a.gz"
BINDING="src_binding_simdutf_release_aarch64-linux-android.rs"

download_verified() {
  local url="$1" path="$2" sha="$3"
  if [[ ! -f "$path" ]]; then
    echo "Downloading $url -> $path"
    curl --fail --location --retry 3 --silent --show-error "$url" -o "$path"
  fi
  printf '%s  %s\n' "$sha" "$path" | sha256sum --check --status || {
    echo "Checksum mismatch: $path" >&2
    rm -f "$path"
    exit 1
  }
}

download_verified "$ANDROID_BASE/$ANDROID_ARCHIVE" "$V8/$ANDROID_ARCHIVE" "0e2d1d8c4101cc6ff7242dd7252835e63884d2bba7e9c8c6463443ee6625fee8"
download_verified "$HOST_BASE/$HOST_ARCHIVE" "$V8/$HOST_ARCHIVE" "f48762ca10d1f1fc605a441c5ae430ec8ce1e9e80f14d78fbc42cb878c30b476"
download_verified "$ANDROID_BASE/$BINDING" "$V8/$BINDING" "7727826ae479bdb645e807239fb12d1f8e2e23de7a6cf16f5ee592690d1d8506"

SNAPSHOT_GZ="$CACHE/obscura-v0.2.6-v8-150.4.0-android-arm64.bin.gz"
SNAPSHOT="$CACHE/obscura-v0.2.6-v8-150.4.0-android-arm64.bin"
if [[ ! -f "$SNAPSHOT_GZ" ]]; then
  SNAPSHOT_URL="https://raw.githubusercontent.com/bd-loser/obscura-termux/main/snapshots/obscura-v0.2.6-v8-150.4.0-android-arm64.bin.gz"
  echo "Downloading $SNAPSHOT_URL -> $SNAPSHOT_GZ"
  curl --fail --location --retry 3 --silent --show-error "$SNAPSHOT_URL" -o "$SNAPSHOT_GZ"
fi
gzip --decompress --force --keep "$SNAPSHOT_GZ"
printf '%s  %s\n' "9ba0455fa47694886a9af137bfa94098fa11e308207c35eb20d4aa3b7487c4d8" "$SNAPSHOT" | sha256sum --check --status || {
  echo "Android V8 snapshot checksum mismatch." >&2
  exit 1
}

# Resolve the exact transitive dependency graph before patching deno_core.
cargo fetch --manifest-path "$CRATE/Cargo.toml"
REGISTRY_DIR="$(find "${CARGO_HOME:-$HOME/.cargo}/registry/src" -maxdepth 2 -type d -name 'deno_core-0.412.0' -print -quit)"
if [[ -z "$REGISTRY_DIR" ]]; then
  echo "Could not locate fetched deno_core 0.412.0 source." >&2
  exit 1
fi
PATCHED="$CRATE/obscura-patches/deno_core"
if [[ ! -d "$PATCHED" ]]; then
  cp -a "$REGISTRY_DIR" "$PATCHED"
fi
TTY="$PATCHED/uv_compat/tty.rs"
python3 - "$TTY" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
source = path.read_text()
old = '  #[cfg(not(any(target_os = "macos", target_os = "linux")))]\n  fn errno_location()'
new = '''  // Android Bionic exposes errno through __errno rather than __errno_location.
  #[cfg(target_os = "android")]
  fn errno_location() -> *mut c_int {
    unsafe { libc::__errno() }
  }

  #[cfg(not(any(target_os = "macos", target_os = "linux", target_os = "android")))]
  fn errno_location()'''
if 'unsafe { libc::__errno() }' not in source:
    if source.count(old) != 1:
        raise SystemExit("Unexpected deno_core tty.rs; refusing an unsafe source patch.")
    path.write_text(source.replace(old, new))
PY

python3 - "$CRATE/Cargo.toml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
source = path.read_text()
marker = '[patch.crates-io]'
patch = '[patch.crates-io]\ndeno_core = { path = "obscura-patches/deno_core" }\n'
if marker not in source:
    path.write_text(source.rstrip() + '\n\n' + patch)
elif 'deno_core = { path = "obscura-patches/deno_core" }' not in source:
    raise SystemExit("Cargo.toml already has a conflicting crates.io patch section.")
PY

# Use a snapshot generated and smoke-tested on a real Android ARM64 device.
BUILD_RS="$UPSTREAM/crates/obscura-js/build.rs"
python3 - "$BUILD_RS" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
source = path.read_text()
needle = '    // Detect cross-compilation: build script runs on host, target differs.\n'
insertion = '''    // Use the device-generated startup snapshot for the pinned Android ARM64 build.
    if let Ok(source) = std::env::var("OBSCURA_ANDROID_SNAPSHOT") {
        assert_eq!(std::env::var("TARGET").unwrap(), "aarch64-linux-android");
        std::fs::copy(&source, &snapshot_path).expect("copy Android snapshot");
        println!("cargo:rerun-if-env-changed=OBSCURA_ANDROID_SNAPSHOT");
        println!("cargo:rerun-if-changed={source}");
        println!("cargo:rustc-cfg=obscura_external_bootstrap");
        println!("cargo:rustc-env=OBSCURA_SNAPSHOT_PATH={}", snapshot_path.display());
        return;
    }

'''
if 'Use the device-generated startup snapshot for the pinned Android ARM64 build.' not in source:
    if source.count(needle) != 1:
        raise SystemExit("Unexpected Obscura build.rs; refusing to patch snapshot generation.")
    path.write_text(source.replace(needle, insertion + needle))
PY

NDK_BIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
CC="$NDK_BIN/aarch64-linux-android28-clang"
test -x "$CC"
BUILTINS="$(find "$NDK/toolchains/llvm/prebuilt/linux-x86_64/lib/clang" -name 'libclang_rt.builtins-aarch64-android.a' -type f | sort -V | tail -n 1)"
test -n "$BUILTINS"

ASM="$ROOT/scripts/obscura_android_tls_align.S"
TLS_OBJECT="$CACHE/android-tls-align.o"
"$CC" -c "$ASM" -o "$TLS_OBJECT"

export RUSTY_V8_MIRROR="$CACHE/v8"
export RUSTY_V8_SRC_BINDING_PATH="$V8/$BINDING"
export RUSTY_V8_ARCHIVE="$V8/$ANDROID_ARCHIVE"
export OBSCURA_ANDROID_SNAPSHOT="$SNAPSHOT"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$CC"
export CC_aarch64_linux_android="$CC"
export AR_aarch64_linux_android="$NDK_BIN/llvm-ar"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=$TLS_OBJECT -C link-arg=-Wl,-u,__obscura_android_tls_align -C link-arg=$BUILTINS -C link-arg=-Wl,-z,max-page-size=16384"
export CARGO_BUILD_JOBS=2
export CARGO_INCREMENTAL=0

if [[ -n "${GITHUB_ENV:-}" ]]; then
  {
    echo "RUSTY_V8_MIRROR=$RUSTY_V8_MIRROR"
    echo "RUSTY_V8_SRC_BINDING_PATH=$RUSTY_V8_SRC_BINDING_PATH"
    echo "RUSTY_V8_ARCHIVE=$RUSTY_V8_ARCHIVE"
    echo "OBSCURA_ANDROID_SNAPSHOT=$OBSCURA_ANDROID_SNAPSHOT"
    echo "CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER"
    echo "CC_aarch64_linux_android=$CC_aarch64_linux_android"
    echo "AR_aarch64_linux_android=$AR_aarch64_linux_android"
    echo "CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS=$CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS"
    echo "CARGO_BUILD_JOBS=$CARGO_BUILD_JOBS"
    echo "CARGO_INCREMENTAL=$CARGO_INCREMENTAL"
  } >> "$GITHUB_ENV"
fi

echo "Prepared pinned Obscura v0.2.6 source and Android ARM64 toolchain inputs."

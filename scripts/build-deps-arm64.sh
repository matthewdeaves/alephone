#!/usr/bin/env bash
# build-deps-arm64.sh - build the arm64 dependency prefix from pre-fetched tarballs,
# offline, on an Apple Silicon Mac with Xcode (the leased VM; see arm64-lease.sh).
# usage: ALEPHONE_ARM64_VENDOR=<dir> ALEPHONE_ARM64_PREFIX=<dir> scripts/build-deps-arm64.sh
# post:  $PREFIX/sdl2 (shared SDL2) and $PREFIX/deps (static boost filesystem and
#        system, asio, freetype, SDL2_ttf, libsndfile, openal-soft) for build-arm64.sh.
# Same dependency set as the ppc and intel slices (build-deps-intel.sh), current versions.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/arm64-pins.sh
. "$HERE/arm64-pins.sh"
VENDOR="${ALEPHONE_ARM64_VENDOR:?set ALEPHONE_ARM64_VENDOR to the dir holding the pinned tarballs}"
PREFIX="${ALEPHONE_ARM64_PREFIX:?set ALEPHONE_ARM64_PREFIX to the build prefix}"
VMIN=11.0
SDL_DIR="$PREFIX/sdl2"
DEPS="$PREFIX/deps"
SRC="$PREFIX/src"

[ "$(uname -m)" = arm64 ] || { echo "build-deps-arm64.sh: needs an Apple Silicon Mac (uname -m says $(uname -m))" >&2; exit 1; }
JOBS="$(sysctl -n hw.ncpu)"
mkdir -p "$SRC" "$DEPS/lib" "$DEPS/include"

sha256_ok() { echo "$1  $2" | shasum -a 256 -c - >/dev/null 2>&1; }

# unpack <file-name>: check the vendored tarball against its pin, unpack under $SRC, print the dir.
unpack() {
	local entry name sha dir
	for entry in "${ARM64_PINS[@]}"; do
		IFS='|' read -r name sha _ <<<"$entry"
		[ "$name" = "$1" ] && break
		name=
	done
	[ -n "$name" ] || { echo "build-deps-arm64.sh: $1 has no pin in arm64-pins.sh" >&2; exit 1; }
	[ -f "$VENDOR/$name" ] || { echo "build-deps-arm64.sh: $VENDOR/$name missing" >&2; exit 1; }
	sha256_ok "$sha" "$VENDOR/$name" || { echo "build-deps-arm64.sh: $name is not sha256 $sha" >&2; exit 1; }
	dir="$SRC/${name%.tar.gz}"
	rm -rf "$dir" && mkdir -p "$dir"
	tar xzf "$VENDOR/$name" -C "$dir" --strip-components=1
	printf '%s' "$dir"
}

use_vendored_cmake() {
	command -v cmake >/dev/null 2>&1 && return 0
	local d
	d="$(unpack cmake-3.31.6-macos-universal.tar.gz)"
	PATH="$d/CMake.app/Contents/bin:$PATH"
	export PATH
}

# SDL2 is shared: the engine bundles the dylib in Frameworks/.
build_sdl2() {
	[ -f "$SDL_DIR/lib/libSDL2-2.0.0.dylib" ] && return 0
	echo "==> [1/7] SDL2 2.32.4"
	local d; d="$(unpack SDL2-2.32.4.tar.gz)"
	mkdir -p "$d/build-arm64"
	( cd "$d/build-arm64" \
		&& CFLAGS="-arch arm64 -mmacosx-version-min=$VMIN -O2" LDFLAGS="-arch arm64 -mmacosx-version-min=$VMIN" \
			../configure --prefix="$SDL_DIR" --build=arm64-apple-darwin --enable-shared --disable-static >/dev/null \
		&& make -j"$JOBS" >/dev/null && make install >/dev/null )
}

build_freetype() {
	[ -f "$DEPS/lib/libfreetype.a" ] && return 0
	echo "==> [2/7] FreeType 2.12.1"
	local d; d="$(unpack freetype-2.12.1.tar.gz)"
	( cd "$d" \
		&& CC=clang CFLAGS="-O2 -arch arm64 -mmacosx-version-min=$VMIN -fPIC" \
			./configure --prefix="$DEPS" --build=arm64-apple-darwin --enable-static --disable-shared \
				--without-zlib --without-bzip2 --without-png --without-harfbuzz --without-brotli >/dev/null \
		&& make -j"$JOBS" >/dev/null && make install >/dev/null )
}

build_sdl2_ttf() {
	[ -f "$DEPS/lib/libSDL2_ttf.a" ] && return 0
	echo "==> [3/7] SDL2_ttf 2.24.0"
	local d; d="$(unpack SDL2_ttf-2.24.0.tar.gz)"
	cmake -S "$d" -B "$d/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
		-DCMAKE_OSX_DEPLOYMENT_TARGET="$VMIN" -DBUILD_SHARED_LIBS=OFF -DSDL2TTF_HARFBUZZ=OFF \
		-DSDL2TTF_VENDORED=OFF -DSDL2TTF_SAMPLES=OFF \
		-DFREETYPE_INCLUDE_DIRS="$DEPS/include/freetype2" -DFREETYPE_LIBRARY="$DEPS/lib/libfreetype.a" \
		-DSDL2_INCLUDE_DIR="$SDL_DIR/include/SDL2" -DSDL2_LIBRARY="$SDL_DIR/lib/libSDL2.dylib" \
		-DCMAKE_INSTALL_PREFIX="$DEPS" >/dev/null
	cmake --build "$d/build" -j"$JOBS" >/dev/null && cmake --install "$d/build" >/dev/null
}

# Boost.Filesystem and System are the only compiled libraries; layout=system names them
# libboost_filesystem.a like Homebrew's, which is what configure looks for.
build_boost() {
	[ -f "$DEPS/lib/libboost_filesystem.a" ] && return 0
	echo "==> [4/7] Boost 1.86.0 (filesystem, system)"
	local d; d="$(unpack boost-1.86.0-b2-nodocs.tar.gz)"
	( cd "$d" \
		&& ./bootstrap.sh --with-toolset=clang --prefix="$DEPS" >/dev/null \
		&& ./b2 -j"$JOBS" --prefix="$DEPS" --with-filesystem --with-system link=static variant=release \
			threading=multi --layout=system address-model=64 architecture=arm \
			cxxflags="-std=c++17 -mmacosx-version-min=$VMIN" cflags="-mmacosx-version-min=$VMIN" \
			linkflags="-mmacosx-version-min=$VMIN" install >/dev/null )
}

build_asio() {
	[ -f "$DEPS/include/asio.hpp" ] && return 0
	echo "==> [5/7] Asio 1.28.0"
	local d; d="$(unpack asio-1-28-0.tar.gz)"
	cp -R "$d/asio/include/." "$DEPS/include/"
}

# No external codecs, as in the ppc and intel slices (build-deps-intel.sh).
build_libsndfile() {
	[ -f "$DEPS/lib/libsndfile.a" ] && return 0
	echo "==> [6/7] libsndfile 1.2.2"
	local d="$SRC/libsndfile-1.2.2"
	[ -f "$VENDOR/$SNDFILE_GZ" ] || { echo "build-deps-arm64.sh: $VENDOR/$SNDFILE_GZ missing" >&2; exit 1; }
	rm -rf "$d" && mkdir -p "$d" && tar xzf "$VENDOR/$SNDFILE_GZ" -C "$d" --strip-components=1
	cmake -S "$d" -B "$d/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
		-DCMAKE_OSX_DEPLOYMENT_TARGET="$VMIN" -DBUILD_SHARED_LIBS=OFF -DBUILD_PROGRAMS=OFF \
		-DBUILD_EXAMPLES=OFF -DBUILD_TESTING=OFF -DENABLE_EXTERNAL_LIBS=OFF -DENABLE_MPEG=OFF \
		-DINSTALL_MANPAGES=OFF -DCMAKE_INSTALL_PREFIX="$DEPS" >/dev/null
	cmake --build "$d/build" -j"$JOBS" >/dev/null && cmake --install "$d/build" >/dev/null
}

# HAVE_WFUNCTION_EFFECTS is forced off: Xcode 26's CoreAudioTypes trips its -Werror=function-effects
# and the -Wno flags lose to its CMakeLists.
build_openal() {
	[ -f "$DEPS/lib/libopenal.a" ] && return 0
	echo "==> [7/7] openal-soft 1.25.2"
	local d; d="$(unpack openal-soft-1.25.2.tar.gz)"
	perl -0pi -e 's/check_cxx_compiler_flag\(-Wfunction-effects HAVE_WFUNCTION_EFFECTS\)\n\s*if\(HAVE_WFUNCTION_EFFECTS\)\n\s*list\(APPEND C_FLAGS \$<\$<COMPILE_LANGUAGE:CXX>:-Wfunction-effects>\)\n\s*endif\(\)/set(HAVE_WFUNCTION_EFFECTS FALSE)/' \
		"$d/CMakeLists.txt"
	cmake -S "$d" -B "$d/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
		-DCMAKE_OSX_DEPLOYMENT_TARGET="$VMIN" -DLIBTYPE=STATIC -DALSOFT_BACKEND_PORTAUDIO=OFF \
		-DALSOFT_BACKEND_PULSEAUDIO=OFF -DALSOFT_UTILS=OFF -DALSOFT_EXAMPLES=OFF \
		-DALSOFT_INSTALL_EXAMPLES=OFF -DALSOFT_INSTALL_UTILS=OFF -DCMAKE_INSTALL_PREFIX="$DEPS" >/dev/null
	cmake --build "$d/build" -j"$JOBS" >/dev/null && cmake --install "$d/build" >/dev/null
}

use_vendored_cmake
build_sdl2
build_freetype
build_sdl2_ttf
build_boost
build_asio
build_libsndfile
build_openal
echo "[deps-arm64] done: $SDL_DIR and $DEPS"

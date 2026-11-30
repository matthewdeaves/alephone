#!/usr/bin/env bash
# build-arm64.sh - build the native arm64 (Apple Silicon) slice on this workstation.
#
# Tracks upstream Aleph One and current dependency versions: Homebrew for
# boost/asio/freetype/libsndfile/libpng, static SDL2_ttf and openal-soft built
# from source, and the fleet-pinned SDL2 (~/oldmac/sdl2-arm64).
#
# usage: scripts/build-arm64.sh
# post:  build/alephone-arm64 present, ad-hoc signed, arm64-only, and
#        build/deps-arm64/libSDL2-2.0.0.dylib for package-dmg.sh to bundle.
# env:   ALEPHONE_ARM64_VENDOR=<dir> ALEPHONE_ARM64_PREFIX=<dir> builds every dependency
#        from the pinned tarballs in <dir> (build-deps-arm64.sh) instead of using Homebrew:
#        the leased-VM route, offline (arm64-lease.sh). ALEPHONE_SOURCE_STAMP_SH names a
#        copy of source-stamp.sh when there is no sibling build-host checkout.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "${ALEPHONE_SOURCE_STAMP_SH:-$("$REPO_ROOT/scripts/shared.sh" --resolve source-stamp.sh)}"
. "$REPO_ROOT/scripts/source-stamp-excludes.sh"

if [ "$(uname -m)" != "arm64" ]; then
	echo "build-arm64.sh: this machine is $(uname -m), not arm64." >&2
	echo "build-arm64.sh: the arm64 slice must be built on an Apple Silicon Mac." >&2
	exit 1
fi

VMIN=11.0   # no arm64 Mac shipped before Big Sur

VENDOR="${ALEPHONE_ARM64_VENDOR:-}"
if [ -n "$VENDOR" ]; then
	# Leased VM: no Homebrew, everything under the prefix the caller wipes.
	PREFIX="${ALEPHONE_ARM64_PREFIX:?set ALEPHONE_ARM64_PREFIX with ALEPHONE_ARM64_VENDOR}"
	"$REPO_ROOT/scripts/build-deps-arm64.sh"
	SDL_DIR="$PREFIX/sdl2"
	DEPS="$PREFIX/deps"
	STATICONLY="$DEPS/lib"
	BOOST="$DEPS"
	ASIO="$DEPS"
	FREETYPE="$DEPS"
	SNDFILE="$DEPS"
	BUILD_DIR="$PREFIX/build-arm64"
	LOG_DIR="$PREFIX"
	SDL_TTF_LIBS="-L$DEPS/lib -lSDL2_ttf -lfreetype"
	SNDFILE_LIBS="-L$STATICONLY -lsndfile"
else
	SDL_DIR="$HOME/oldmac/sdl2-arm64"
	DEPS="$HOME/oldmac/alephone-arm64-deps"
	STATICONLY="$DEPS/static-only"
	BOOST="$(brew --prefix boost)"
	ASIO="$(brew --prefix asio)"
	FREETYPE="$(brew --prefix freetype)"
	SNDFILE="$(brew --prefix libsndfile)"
	BUILD_DIR="$HOME/oldmac/alephone/build-arm64"
	LOG_DIR=/tmp
	SDL_TTF_LIBS="-L$DEPS/lib -lSDL2_ttf -L$STATICONLY -lfreetype -lpng -lbz2"
	SNDFILE_LIBS="-L$STATICONLY -lsndfile -lFLAC -lvorbis -lvorbisenc -logg -lopus -lmpg123 -lmp3lame"
fi

if [ ! -f "$SDL_DIR/lib/libSDL2-2.0.0.dylib" ]; then
	echo "build-arm64.sh: $SDL_DIR not found." >&2
	echo "build-arm64.sh: this is the fleet's shared pinned SDL2 2.32.4 build" >&2
	echo "  (old-mac-build-host docs/apple-silicon-arm64.md) -- provision it the" >&2
	echo "  same way that repo's build-arm64.sh drivers do, then re-run." >&2
	exit 1
fi

# ensure_arm64_deps: build the deps Homebrew can't give in the shape this port needs, once.
# - SDL2_ttf static, against the pinned SDL2 (Homebrew's links the sdl2-compat shim).
# - openal-soft static (Homebrew ships a dylib only), with HAVE_WFUNCTION_EFFECTS forced off:
#   Xcode 26 CoreAudioTypes trips its -Werror=function-effects and -Wno flags lose to its CMakeLists.
# - static-only/: symlinks to only the .a of each Homebrew dep, so a bare -lname cannot pick a
#   dylib and the slice bundles just SDL2 (see BUGFIXES.md, 2026-09-28 arm64 entries).
ensure_arm64_deps() {
	mkdir -p "$DEPS/lib" "$DEPS/include" "$STATICONLY"

	if [ ! -f "$DEPS/lib/libSDL2_ttf.a" ]; then
		echo "[build-arm64] building static SDL2_ttf (one-time)..."
		_work="$(mktemp -d)"
		trap '[ -n "${_work:-}" ] && rm -rf "$_work"' RETURN
		curl -sL "https://github.com/libsdl-org/SDL_ttf/releases/download/release-2.24.0/SDL2_ttf-2.24.0.tar.gz" \
			-o "$_work/SDL2_ttf-2.24.0.tar.gz"
		tar xzf "$_work/SDL2_ttf-2.24.0.tar.gz" -C "$_work"
		cmake -S "$_work/SDL2_ttf-2.24.0" -B "$_work/SDL2_ttf-2.24.0/build" \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_OSX_DEPLOYMENT_TARGET="$VMIN" \
			-DBUILD_SHARED_LIBS=OFF \
			-DSDL2TTF_HARFBUZZ=OFF \
			-DSDL2TTF_VENDORED=OFF \
			-DSDL2TTF_SAMPLES=OFF \
			-DFREETYPE_INCLUDE_DIRS="$FREETYPE/include/freetype2" \
			-DFREETYPE_LIBRARY="$FREETYPE/lib/libfreetype.a" \
			-DSDL2_INCLUDE_DIR="$SDL_DIR/include/SDL2" \
			-DSDL2_LIBRARY="$SDL_DIR/lib/libSDL2.dylib" \
			-DCMAKE_INSTALL_PREFIX="$DEPS"
		cmake --build "$_work/SDL2_ttf-2.24.0/build" -j"$(sysctl -n hw.ncpu)"
		cmake --install "$_work/SDL2_ttf-2.24.0/build"
		rm -rf "$_work"
		trap - RETURN
	fi

	if [ ! -f "$DEPS/lib/libopenal.a" ]; then
		echo "[build-arm64] building static openal-soft 1.25.2 (one-time)..."
		_work="$(mktemp -d)"
		trap '[ -n "${_work:-}" ] && rm -rf "$_work"' RETURN
		curl -sL "https://github.com/kcat/openal-soft/archive/refs/tags/1.25.2.tar.gz" \
			-o "$_work/openal-soft-1.25.2.tar.gz"
		tar xzf "$_work/openal-soft-1.25.2.tar.gz" -C "$_work"
		_oal="$_work/openal-soft-1.25.2"
		# Force HAVE_WFUNCTION_EFFECTS off (see ensure_arm64_deps header).
		perl -0pi -e 's/check_cxx_compiler_flag\(-Wfunction-effects HAVE_WFUNCTION_EFFECTS\)\n\s*if\(HAVE_WFUNCTION_EFFECTS\)\n\s*list\(APPEND C_FLAGS \$<\$<COMPILE_LANGUAGE:CXX>:-Wfunction-effects>\)\n\s*endif\(\)/set(HAVE_WFUNCTION_EFFECTS FALSE)/' \
			"$_oal/CMakeLists.txt"
		cmake -S "$_oal" -B "$_oal/build" \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_OSX_DEPLOYMENT_TARGET="$VMIN" \
			-DLIBTYPE=STATIC \
			-DALSOFT_BACKEND_PORTAUDIO=OFF \
			-DALSOFT_BACKEND_PULSEAUDIO=OFF \
			-DALSOFT_UTILS=OFF \
			-DALSOFT_EXAMPLES=OFF \
			-DALSOFT_INSTALL_EXAMPLES=OFF \
			-DALSOFT_INSTALL_UTILS=OFF \
			-DCMAKE_INSTALL_PREFIX="$DEPS"
		cmake --build "$_oal/build" -j"$(sysctl -n hw.ncpu)"
		cmake --install "$_oal/build"
		rm -rf "$_work"
		trap - RETURN
	fi

	for pair in \
		"boost/lib/libboost_filesystem.a:$BOOST" \
		"freetype/lib/libfreetype.a:$FREETYPE" \
		"libsndfile/lib/libsndfile.a:$SNDFILE" \
		"libpng/lib/libpng16.a:$(brew --prefix libpng)" \
		"flac/lib/libFLAC.a:$(brew --prefix flac)" \
		"libogg/lib/libogg.a:$(brew --prefix libogg)" \
		"libvorbis/lib/libvorbis.a:$(brew --prefix libvorbis)" \
		"libvorbis/lib/libvorbisenc.a:$(brew --prefix libvorbis)" \
		"opus/lib/libopus.a:$(brew --prefix opus)" \
		"mpg123/lib/libmpg123.a:$(brew --prefix mpg123)" \
		"lame/lib/libmp3lame.a:$(brew --prefix lame)" \
		; do
		_rel="${pair%%:*}"; _prefix="${pair##*:}"
		_base="$(basename "$_rel")"
		_src="$_prefix/lib/$_base"
		[ -f "$_src" ] || { echo "build-arm64.sh: missing $_src (brew install ${_rel%%/*})" >&2; exit 1; }
		ln -sf "$_src" "$STATICONLY/$_base"
	done
	# libpng's own archive is libpng16.a; alephone's SDL_TTF_LIBS below links
	# it as -lpng.
	ln -sf "$(brew --prefix libpng)/lib/libpng16.a" "$STATICONLY/libpng.a"
}

[ -n "$VENDOR" ] || ensure_arm64_deps

# Build in a private copy so a concurrent session's tree is never touched.
echo "[build-arm64] syncing source tree to $BUILD_DIR..."
mkdir -p "$BUILD_DIR"
# shellcheck disable=SC2046 # excludes are a deliberate word list
rsync -az --delete $(source_stamp_rsync_excludes "$SOURCE_STAMP_EXCLUDES") \
	"$REPO_ROOT/" "$BUILD_DIR/"
_stamp_arm64="$(source_stamp_compute "$REPO_ROOT" "$SOURCE_STAMP_EXCLUDES")"

cd "$BUILD_DIR"

# rsync loses autotools' mtime order; restore it so make never tries to regenerate configure.
touch -t 202001010000 configure.ac acinclude.m4
find . \( -name '*.m4' ! -name aclocal.m4 -o -name Makefile.am \) -exec touch -t 202001010000 {} +
touch -t 202001020000 aclocal.m4
touch -t 202001030000 configure config.h.in
find . -name Makefile.in -exec touch -t 202001030000 {} +

export CC=clang
export CXX=clang++
export OBJCXX=clang++
# Restrictive on purpose: only our own prefixes are visible, so configure cannot pick up Homebrew dylibs.
export PKG_CONFIG_PATH="$DEPS/lib/pkgconfig:$SDL_DIR/lib/pkgconfig"

COMMON_CFLAGS="-O2 -mmacosx-version-min=$VMIN"
COMMON_CXXFLAGS="-O2 -std=c++17 -mmacosx-version-min=$VMIN"
# -lc++ always: the boost probe puts a static C++ lib on later plain-C link tests.
COMMON_LDFLAGS="-mmacosx-version-min=$VMIN -L$STATICONLY -L$DEPS/lib -L$SDL_DIR/lib -L$BOOST/lib -lc++ -lobjc -framework Cocoa -framework CoreFoundation -framework ApplicationServices -framework AudioToolbox -framework AudioUnit -framework CoreAudio -framework Carbon -framework IOKit -Wl,-w"
COMMON_CPPFLAGS="-I$DEPS/include -I$SDL_DIR/include -I$SDL_DIR/include/SDL2 -I$ASIO/include -I$FREETYPE/include/freetype2 -I$BOOST/include"

echo "[configure] configuring alephone for arm64-apple-darwin (native)..."
./configure \
    --without-vpx --without-matroska --without-ebml --without-libyuv --without-nfd \
    --without-curl --without-zzip --without-miniupnpc --without-sdl_image --disable-steam --without-catch2 \
    --without-vorbis --without-vorbisenc --without-png \
    --with-boost="$BOOST" \
    --with-boost-libdir="$STATICONLY" \
    CC="$CC" CXX="$CXX" OBJCXX="$OBJCXX" \
    CFLAGS="$COMMON_CFLAGS" \
    CXXFLAGS="$COMMON_CXXFLAGS" \
    OBJCXXFLAGS="$COMMON_CXXFLAGS" \
    CPPFLAGS="$COMMON_CPPFLAGS" \
    LDFLAGS="$COMMON_LDFLAGS" \
    BOOST_CPPFLAGS="-I$BOOST/include" \
    SDL_CFLAGS="-I$SDL_DIR/include -I$SDL_DIR/include/SDL2 -D_THREAD_SAFE" \
    SDL_LIBS="-L$SDL_DIR/lib -lSDL2 -lobjc -framework Cocoa -framework Carbon -framework IOKit -framework CoreAudio -framework AudioToolbox -framework AudioUnit" \
    SDL_TTF_CFLAGS="-I$DEPS/include -I$DEPS/include/SDL2 -I$FREETYPE/include/freetype2 -D_THREAD_SAFE" \
    SDL_TTF_LIBS="$SDL_TTF_LIBS" \
    ZLIB_CFLAGS="-DAO_ZLIB_PRESET=1" \
    ZLIB_LIBS="-lz" \
    SNDFILE_CFLAGS="-I$SNDFILE/include" \
    SNDFILE_LIBS="$SNDFILE_LIBS" \
    OPENAL_CFLAGS="-I$DEPS/include -I$DEPS/include/AL" \
    OPENAL_LIBS="-L$DEPS/lib -lopenal" \
    > "$LOG_DIR/alephone_arm64_config.log" 2>&1 || { tail -60 "$LOG_DIR/alephone_arm64_config.log"; exit 1; }

echo "[build] running make -j$(sysctl -n hw.ncpu)..."
make -j"$(sysctl -n hw.ncpu)" > "$LOG_DIR/alephone_arm64_build.log" 2>&1 || { tail -60 "$LOG_DIR/alephone_arm64_build.log"; exit 1; }

echo "[build] arm64 slice build succeeded: $(ls -la Source_Files/alephone)"

# Retarget SDL2 on the thin slice, before lipo: install_name_tool chokes on fat files (docs/apple-silicon-arm64.md in the build host).
install_name_tool -change "$SDL_DIR/lib/libSDL2-2.0.0.dylib" \
	@executable_path/../Frameworks/libSDL2-2.0.0.dylib \
	Source_Files/alephone

# arm64 binaries are KERN_KILLED at exec if unsigned or mis-signed -- fatal,
# not cosmetic, unlike ppc/x86_64 where an unsigned binary merely triggers a
# Gatekeeper prompt. Ad-hoc sign now; package-dmg.sh's later `codesign
# --force --deep` on the whole .app re-signs every slice anyway, but a slice
# that cannot even be verified here would be a much more confusing failure
# to chase after lipo.
codesign --force --sign - Source_Files/alephone
codesign --verify --verbose=1 Source_Files/alephone

GOT="$(lipo -archs Source_Files/alephone)"
[ "$GOT" = "arm64" ] || { echo "[build-arm64] expected arm64, got '$GOT'" >&2; exit 1; }

mkdir -p "$REPO_ROOT/build" "$REPO_ROOT/build/deps-arm64"
rsync -a Source_Files/alephone "$REPO_ROOT/build/alephone-arm64"
rsync -a "$SDL_DIR/lib/libSDL2-2.0.0.dylib" "$REPO_ROOT/build/deps-arm64/libSDL2-2.0.0.dylib"
echo "[build] fetched build/alephone-arm64 and build/deps-arm64/libSDL2-2.0.0.dylib"
otool -hv "$REPO_ROOT/build/alephone-arm64"

# Written LAST, after the codesign/lipo assertions above, so a slice that
# failed either leaves no stamp -- matching source-stamp.sh's own documented
# ordering requirement (a driver that mutates/produces output must stamp
# after, not before, or a failed build can still read as fresh).
mkdir -p "$REPO_ROOT/build/stamp-arm64"
source_stamp_write "$REPO_ROOT/build/stamp-arm64" "$_stamp_arm64"

echo "[build] DONE: build/alephone-arm64"

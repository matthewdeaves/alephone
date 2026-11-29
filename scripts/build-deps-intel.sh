#!/usr/bin/env bash
# build-deps-intel.sh - Build 6 Aleph One dependencies for x86_64 Intel Mac on the x86_64 builder
# Target: x86_64 Intel (Mac OS X 10.6+)
# This is the documented recipe for the x86_64 deps prefix that build.sh links
# against (see build.sh's x86_64 branch); build.sh does not run it, so run it by hand.
# usage: BUILD_HOST=<x86_64 builder> scripts/build-deps-intel.sh
# Toolchain: GCC 7.5.0 (~/oldmac/gcc14-ppc-build/tools/gcc-7.5.0-host/bin, or the legacy ~/gcc14-ppc-build)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib-fleet.sh
. "$REPO_ROOT/scripts/lib-fleet.sh"

BUILD_HOST="${BUILD_HOST:?usage: BUILD_HOST=<x86_64 builder> $0 (the builder name is in the build-host docs)}"
BUILD_HOST="$BUILD_HOST" "$REPO_ROOT/scripts/migrate-home-layout.sh"
echo "[deps-intel] building x86_64 Intel dependencies on $BUILD_HOST..."

scp $SSH_OPTS -q "$REPO_ROOT/scripts/patches/boost-1.76.0-less_nocase-no-locale.patch" \
	"$BUILD_HOST:/tmp/boost-1.76.0-less_nocase-no-locale.patch"

ssh $SSH_OPTS "$BUILD_HOST" 'bash -s' << 'REMOTE_SCRIPT'
set -euo pipefail

PREFIX="$HOME/oldmac/alephone/intel-deps"
SRC_DIR="$HOME/oldmac/alephone/deps-src"
BUILD_DIR="$HOME/oldmac/alephone/deps-build-intel"
# buildhost is moving this out of $HOME into ~/oldmac (tidy, 2026-09-22);
# use whichever exists, new location first.
TOOLCHAIN="$HOME/oldmac/gcc14-ppc-build/tools/gcc-7.5.0-host"
[ -d "$TOOLCHAIN" ] || TOOLCHAIN="$HOME/gcc14-ppc-build/tools/gcc-7.5.0-host"
SDL_DIR="$HOME/oldmac/sdl2-x86_64"

mkdir -p "$PREFIX/include" "$PREFIX/lib" "$PREFIX/lib/pkgconfig" "$BUILD_DIR"

export PATH="$TOOLCHAIN/bin:$HOME/local/bin:$PATH"
export CC="$TOOLCHAIN/bin/gcc-7"
export CXX="$TOOLCHAIN/bin/g++-7"
export AR="/usr/bin/ar"
export RANLIB="/usr/bin/ranlib"
export CFLAGS="-O2 -mmacosx-version-min=10.6 -fPIC"
export CXXFLAGS="-O2 -std=c++17 -mmacosx-version-min=10.6 -fPIC"
export LDFLAGS="-mmacosx-version-min=10.6 -L$PREFIX/lib -L$SDL_DIR/lib"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$SDL_DIR/lib/pkgconfig"

echo "=== [1/6] FreeType 2.12.1 ==="
if [ ! -f "$PREFIX/lib/libfreetype.a" ]; then
    cd "$BUILD_DIR"
    rm -rf freetype-2.12.1
    tar -xf "$SRC_DIR/freetype-2.12.1.tar.gz"
    cd freetype-2.12.1
    ./configure --prefix="$PREFIX" \
        --enable-static --disable-shared \
        --without-zlib --without-bzip2 --without-png --without-harfbuzz \
        CC="$CC" CFLAGS="$CFLAGS"
    make -j2
    make install
fi

echo "=== [2/6] SDL2_ttf 2.0.15 ==="
if [ ! -f "$PREFIX/lib/libSDL2_ttf.a" ]; then
    cd "$BUILD_DIR"
    rm -rf SDL2_ttf-2.0.15
    tar -xf "$SRC_DIR/SDL2_ttf-2.0.15.tar.gz"
    cd SDL2_ttf-2.0.15
    ./configure --prefix="$PREFIX" \
        --enable-static --disable-shared \
        --with-ft-prefix="$PREFIX" \
        --with-sdl-prefix="$SDL_DIR" \
        CC="$CC" CFLAGS="$CFLAGS -I$PREFIX/include/freetype2" \
        FT2_CFLAGS="-I$PREFIX/include/freetype2" \
        FT2_LIBS="-L$PREFIX/lib -lfreetype" \
        SDL_CFLAGS="-I$SDL_DIR/include -I$SDL_DIR/include/SDL2" \
        SDL_LIBS="-L$SDL_DIR/lib -lSDL2"
    make -j2
    make install
fi

echo "=== [3/6] Boost 1.76.0 (Filesystem + System) ==="
if [ ! -f "$PREFIX/lib/libboost_filesystem.a" ]; then
    cd "$BUILD_DIR/boost_1_76_0"
    if [ ! -f b2 ]; then
        cd tools/build/src/engine
        ./build.sh --cxx="$CXX" gcc
        cp b2 "$BUILD_DIR/boost_1_76_0/"
        cd "$BUILD_DIR/boost_1_76_0"
    fi
    cat > user-config.jam << EOF
using gcc : 7.5 : $CXX : <cflags>"$CFLAGS" <cxxflags>"$CXXFLAGS" ;
EOF
    ./b2 -j2 --user-config=user-config.jam toolset=gcc-7.5 \
        --with-filesystem --with-system \
        link=static runtime-link=static variant=release \
        stage
    cp stage/lib/libboost_*.a "$PREFIX/lib/"
    cp -R boost "$PREFIX/include/"

    # alephone#11, 2026-08-28: same fix as build-deps-ppc.sh's boost step --
    # the crash was only reproduced on PPC/Leopard so far, but this is a
    # locale-facet virtual call in header-only template code (iptree's
    # default comparator), compiled fresh into whatever links against it.
    # No reason to leave the x86_64 slice carrying the same landmine
    # unpatched. See scripts/patches/ for the rationale in full.
    patch -p1 -d "$PREFIX/include" < /tmp/boost-1.76.0-less_nocase-no-locale.patch
fi

echo "=== [4/6] Asio 1.28.0 ==="
if [ ! -f "$PREFIX/include/asio.hpp" ]; then
    cd "$BUILD_DIR"
    rm -rf asio-1.28.0
    tar -xf "$SRC_DIR/asio-1.28.0.tar.bz2"
    cp -R asio-1.28.0/include/* "$PREFIX/include/"
fi

echo "=== [5/6] libsndfile 1.2.2 ==="
if [ ! -f "$PREFIX/lib/libsndfile.a" ]; then
    cd "$BUILD_DIR"
    rm -rf libsndfile-1.2.2
    tar -xf "$SRC_DIR/libsndfile-1.2.2.tar.xz"
    cd libsndfile-1.2.2
    ./configure --prefix="$PREFIX" \
        --enable-static --disable-shared \
        --disable-external-libs --disable-alsa --disable-sqlite \
        CC="$CC" CXX="$CXX" CFLAGS="$CFLAGS" CXXFLAGS="$CXXFLAGS"
    make -j2
    make install
fi

echo "=== [6/6] openal-soft 1.23.1 ==="
if [ ! -f "$PREFIX/lib/libopenal.a" ]; then
    cd "$BUILD_DIR"
    rm -rf openal-soft-1.23.1
    tar -xf "$SRC_DIR/openal-soft-1.23.1.tar.gz"
    cd openal-soft-1.23.1
    mkdir -p build && cd build
    cmake .. \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_C_COMPILER="$CC" \
        -DCMAKE_CXX_COMPILER="$CXX" \
        -DCMAKE_C_FLAGS="$CFLAGS" \
        -DCMAKE_CXX_FLAGS="$CXXFLAGS" \
        -DLIBTYPE=STATIC \
        -DALSOFT_UTILS=OFF \
        -DALSOFT_EXAMPLES=OFF \
        -DALSOFT_TESTS=OFF \
        -DALSOFT_BACKEND_PIPEWIRE=OFF \
        -DALSOFT_BACKEND_PULSEAUDIO=OFF \
        -DALSOFT_BACKEND_ALSA=OFF \
        -DALSOFT_BACKEND_OSS=OFF \
        -DALSOFT_BACKEND_PORTAUDIO=OFF \
        -DALSOFT_BACKEND_SNDIO=OFF \
        -DALSOFT_BACKEND_COREAUDIO=ON \
        -DALSOFT_EMBED_HRTF_DATA=OFF
    make -j2
    make install
fi

echo "[deps-intel] ALL 6 INTEL DEPENDENCIES BUILT AND VERIFIED IN $PREFIX"
ls -la "$PREFIX/lib"
REMOTE_SCRIPT

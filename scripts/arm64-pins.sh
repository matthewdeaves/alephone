# shellcheck shell=bash disable=SC2034
# SOURCED, NOT RUN. The pinned third-party inputs of the arm64 slice, one place for
# build-deps-arm64.sh (builds them) and arm64-lease.sh (pre-fetches them, so a leased
# VM with no internet can still build). A bump needs its sha256 too. Each entry:
# <file name in the vendor dir>|<sha256>|<url>. The cmake build is used only when the
# build Mac has none.
ARM64_PINS=(
	'SDL2-2.32.4.tar.gz|f15b478253e1ff6dac62257ded225ff4e7d0c5230204ac3450f1144ee806f934|https://github.com/libsdl-org/SDL/releases/download/release-2.32.4/SDL2-2.32.4.tar.gz'
	'SDL2_ttf-2.24.0.tar.gz|0b2bf1e7b6568adbdbc9bb924643f79d9dedafe061fa1ed687d1d9ac4e453bfd|https://github.com/libsdl-org/SDL_ttf/releases/download/release-2.24.0/SDL2_ttf-2.24.0.tar.gz'
	'openal-soft-1.25.2.tar.gz|fb27e5839aa11f0e5b9d33756965291fad5d6909ab928ea1f796f4a1a6877894|https://github.com/kcat/openal-soft/archive/refs/tags/1.25.2.tar.gz'
	'freetype-2.12.1.tar.gz|efe71fd4b8246f1b0b1b9bfca13cfff1c9ad85930340c27df469733bbb620938|https://download.savannah.gnu.org/releases/freetype/freetype-2.12.1.tar.gz'
	'boost-1.86.0-b2-nodocs.tar.gz|2128a4c96862b5c0970c1e34d76b1d57e4a1016b80df85ad39667f30b1deba26|https://github.com/boostorg/boost/releases/download/boost-1.86.0/boost-1.86.0-b2-nodocs.tar.gz'
	'asio-1-28-0.tar.gz|226438b0798099ad2a202563a83571ce06dd13b570d8fded4840dbc1f97fa328|https://github.com/chriskohlhoff/asio/archive/refs/tags/asio-1-28-0.tar.gz'
	'cmake-3.31.6-macos-universal.tar.gz|330b9514f5112e5ed4fb08b8b05803b776fd9b539a6ae12927d14dcc0ee2ba8d|https://github.com/Kitware/CMake/releases/download/v3.31.6/cmake-3.31.6-macos-universal.tar.gz'
)
# libsndfile ships only as .tar.xz and the VM has no xz: arm64-lease.sh bundle checks
# this hash on the original, then repacks it as .tar.gz (the bundle's copy).
SNDFILE_XZ='libsndfile-1.2.2.tar.xz|3799ca9924d3125038880367bf1468e53a1b7e3686a934f098b7e1d286cdb80e|https://github.com/libsndfile/libsndfile/releases/download/1.2.2/libsndfile-1.2.2.tar.xz'
SNDFILE_GZ='libsndfile-1.2.2.tar.gz'

#!/bin/bash
set -euo pipefail

: "${QT_VERSION:?QT_VERSION is not set}"
QT_PATH="${QT_PATH:-$(cd "${GITHUB_WORKSPACE:?}/../Qt" && pwd)}"

SRC_qtbase="$QT_PATH/$QT_VERSION/qtbase-everywhere-src-$QT_VERSION"
SRC_qtsvg="$QT_PATH/$QT_VERSION/qtsvg-everywhere-src-$QT_VERSION"
SRC_qttools="$QT_PATH/$QT_VERSION/qttools-everywhere-src-$QT_VERSION"
SRC_qttranslations="$QT_PATH/$QT_VERSION/qttranslations-everywhere-src-$QT_VERSION"

INSTALL_DIR="$QT_PATH/Qt"
BUILD_DIR="$QT_PATH/$QT_VERSION/build"
NINJA_VERSION=1.13.2

# Passed to every module: a plain cmake build of qtsvg/qttools/qttranslations inherits none of them from qtbase.
APPLE_ARGS=(-DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 "-DCMAKE_OSX_ARCHITECTURES=x86_64;arm64" -DCMAKE_OSX_SYSROOT=macosx
    "-DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew;/usr/local")

if ! command -v ninja > /dev/null; then
    mkdir -p "$QT_PATH/ninja"
    curl -fL -o "$QT_PATH/ninja/ninja-mac.zip" \
        "https://github.com/ninja-build/ninja/releases/download/v$NINJA_VERSION/ninja-mac.zip"
    unzip -q -o "$QT_PATH/ninja/ninja-mac.zip" -d "$QT_PATH/ninja"
    export PATH="$QT_PATH/ninja:$PATH"
fi

clang --version | sed -n 1p
cmake --version | sed -n 1p
echo "ninja $(ninja --version)"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

build_module() {
    local name=$1 src=$2
    shift 2
    mkdir "$BUILD_DIR/$name"
    cd "$BUILD_DIR/$name"
    # bash 3.2 treats an empty "$@" as unbound under set -u.
    cmake -S "$src" -B . -G Ninja -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_PREFIX_PATH="$INSTALL_DIR/lib/cmake" -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_GENERATE_SBOM=OFF \
        "${APPLE_ARGS[@]}" ${1+"$@"}
    cmake --build . --parallel
    cmake --install .
}

#qtbase
mkdir "$BUILD_DIR/qtbase"
cd "$BUILD_DIR/qtbase"
"$SRC_qtbase/configure" -prefix "$INSTALL_DIR" -release -shared -opensource -confirm-license \
    -nomake examples -nomake tests -no-sbom -cmake-generator Ninja \
    -no-pkg-config -no-icu -no-glib -no-dbus -no-zstd -no-feature-brotli -no-feature-gssapi -no-vulkan -no-egl \
    -no-openssl -securetransport \
    -qt-zlib -qt-libpng -qt-libjpeg -qt-pcre -qt-harfbuzz -qt-freetype -qt-doubleconversion -qt-libb2 -qt-libmd4c \
    -qt-sqlite -no-sql-db2 -no-sql-ibase -no-sql-mimer -no-sql-mysql -no-sql-oci -no-sql-odbc -no-sql-psql \
    -- "${APPLE_ARGS[@]}"
cmake --build . --parallel
cmake --install .

#qtsvg
build_module qtsvg "$SRC_qtsvg"

#qttools
build_module qttools "$SRC_qttools" -DFEATURE_linguist=ON -DFEATURE_assistant=OFF -DFEATURE_designer=OFF \
    -DFEATURE_distancefieldgenerator=OFF -DFEATURE_kmap2qmap=OFF -DFEATURE_pixeltool=OFF -DFEATURE_qdbus=OFF \
    -DFEATURE_qev=OFF -DFEATURE_qtattributionsscanner=OFF -DFEATURE_qtdiag=OFF -DFEATURE_qtplugininfo=OFF \
    -DFEATURE_qdoc=OFF -DFEATURE_clang=OFF -DFEATURE_objcnamemangler=OFF

#qttranslations
build_module qttranslations "$SRC_qttranslations"

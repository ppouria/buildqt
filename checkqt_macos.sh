#!/bin/bash
set -euo pipefail
export LC_ALL=C

usage="usage: checkqt_macos.sh files|machos <qt-dir>"
MODE=${1:?$usage}
QT_DIR=${2:?$usage}
QT_DIR=$(cd "$QT_DIR" && pwd)

MIN_MACOS=11.0
ARCHS="x86_64 arm64"

REQUIRED=(
    lib/QtCore.framework/QtCore lib/QtGui.framework/QtGui lib/QtWidgets.framework/QtWidgets
    lib/QtNetwork.framework/QtNetwork lib/QtSvg.framework/QtSvg
    plugins/platforms/libqcocoa.dylib plugins/styles/libqmacstyle.dylib
    plugins/imageformats/libqgif.dylib plugins/imageformats/libqico.dylib plugins/imageformats/libqjpeg.dylib
    plugins/imageformats/libqsvg.dylib plugins/iconengines/libqsvgicon.dylib
    plugins/tls/libqsecuretransportbackend.dylib plugins/tls/libqcertonlybackend.dylib
    bin/lrelease bin/lupdate bin/lconvert bin/macdeployqt libexec/moc libexec/rcc libexec/uic
    lib/cmake/Qt6/Qt6Config.cmake lib/cmake/Qt6LinguistTools/Qt6LinguistToolsConfig.cmake
    lib/cmake/Qt6Svg/Qt6SvgConfig.cmake
)
UNWANTED=(plugins/tls/libqopensslbackend.dylib)

is_macho() {
    local magic=''
    IFS= read -r -n 4 -d '' magic < "$1" || true
    case "$magic" in
        $'\xcf\xfa\xed\xfe' | $'\xca\xfe\xba\xbe' | '!<ar') return 0 ;;
    esac
    return 1
}

check_files() {
    local fail=0 p
    for p in "${REQUIRED[@]}"; do
        if [ -e "$QT_DIR/$p" ]; then
            echo "ok      $p"
        else
            echo "MISSING $p"
            fail=1
        fi
    done
    if compgen -G "$QT_DIR/translations/qtbase_*.qm" > /dev/null; then
        echo "ok      translations/qtbase_*.qm"
    else
        echo "MISSING translations/qtbase_*.qm"
        fail=1
    fi
    for p in "${UNWANTED[@]}"; do
        if [ -e "$QT_DIR/$p" ]; then
            echo "EXTRA   $p"
            fail=1
        fi
    done
    return $fail
}

check_machos() {
    local fail=0 count=0 f a archs info mins links bad
    while IFS= read -r f; do
        is_macho "$f" || continue
        count=$((count + 1))
        bad=""
        archs=$(lipo -archs "$f" 2> /dev/null || true)
        for a in $ARCHS; do
            case " $archs " in
                *" $a "*) ;;
                *) bad="$bad no-$a" ;;
            esac
        done
        if ! info=$(otool -arch all -l "$f" 2>&1); then
            bad="$bad otool-failed"
        fi
        mins=$(awk '$1 == "cmd" { cmd = $2 }
            (cmd == "LC_BUILD_VERSION" && $1 == "minos") || (cmd == "LC_VERSION_MIN_MACOSX" && $1 == "version") { print $2 }' \
            <<< "$info" | sort -u | paste -sd, -)
        if [ "$mins" != "$MIN_MACOS" ]; then bad="$bad minos:${mins:-none}"; fi
        links=$(awk '($1 == "name" || $1 == "path") && $2 ~ /^\/(opt\/homebrew|usr\/local)\// { print $2 }' \
            <<< "$info" | sort -u | paste -sd, -)
        if [ -n "$links" ]; then bad="$bad links:$links"; fi
        # ScreenCaptureKit is macOS 12.3+; a strong link keeps the image from loading on 11.
        if awk '$1 == "cmd" { cmd = $2 }
            cmd == "LC_LOAD_DYLIB" && $1 == "name" && $2 ~ /\/ScreenCaptureKit\.framework\// { found = 1 }
            END { exit !found }' <<< "$info"; then
            bad="$bad strong-link:ScreenCaptureKit"
        fi
        printf '%-80s %-13s %s%s\n' "${f#"$QT_DIR"/}" "${archs:--}" "${mins:--}" "${bad:+  FAIL:$bad}"
        if [ -n "$bad" ]; then fail=1; fi
    done < <(find "$QT_DIR" -type f | sort)
    if [ "$count" -eq 0 ]; then
        echo "no Mach-O files under $QT_DIR" >&2
        fail=1
    fi
    echo "$count Mach-O files checked (want: $ARCHS, minos $MIN_MACOS, nothing from /opt/homebrew or /usr/local)"
    return $fail
}

case "$MODE" in
    files) check_files ;;
    machos) check_machos ;;
    *) echo "$usage" >&2; exit 2 ;;
esac

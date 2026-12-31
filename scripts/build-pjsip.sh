#!/bin/sh
# Fallback (option B): build PJSIP static libraries from source with GNU tools.
#
# PRIMARY Phase-2 path: the prebuilt PJSIP.xcframework 2.18.0 via SPM —
# no build needed (see DESIGN.md §3 and Phase2/README.md). Use this script
# only if the XCFramework route ever breaks.
#
# Runs on macOS with Xcode (CI macOS runner). Produces arm64 device libs
# under pjproject/pjsip/lib etc. Minimum iOS: 16.0.
set -e

PJSIP_TAG="${PJSIP_TAG:-2.18.0}"
WORKDIR="${WORKDIR:-$(pwd)/pjproject-src}"

if [ -d "$WORKDIR" ]; then
    echo "Reusing existing checkout at $WORKDIR"
else
    # The 2.18 release tag is 2.18.0 (SPM version) — fall back to 2.18
    # if the tag ever differs; the docs disagree between the two.
    git clone --depth 1 --branch "$PJSIP_TAG" https://github.com/pjsip/pjproject.git "$WORKDIR" 2>/dev/null \
        || { rm -rf "$WORKDIR"; git clone --depth 1 --branch 2.18 https://github.com/pjsip/pjproject.git "$WORKDIR"; }
fi

cd "$WORKDIR"
git rev-parse HEAD

cat > pjlib/include/pj/config_site.h <<'EOF'
/* iPhone-specific settings (see docs.pjsip.org iOS build guide). */
#define PJ_CONFIG_IPHONE 1
EOF

export MIN_IOS="-miphoneos-version-min=16.0"
./configure-iphone
make dep && make

echo "PJSIP build done. Libraries:"
find pjsip/lib pjmedia/lib pjlib/lib pjnath/lib -name '*.a' | head -20

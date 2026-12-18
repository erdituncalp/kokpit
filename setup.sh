#!/bin/bash
# Generate the macOS project using the reviewed SwiftPM graph.
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:-setup}
usage() {
    echo "Usage: ./setup.sh [--test | --test-reviewed | --help]"
    echo "  default          Generate the project and fetch locked packages"
    echo "  --test           Also run Mac tests with normal Xcode plug-in validation"
    echo "  --test-reviewed  Only for the reviewed lock, skip plug-in validation for this build"
}
if (( $# > 1 )); then usage >&2; exit 2; fi
case "$mode" in
    setup|--test|--test-reviewed) ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

command -v xcodegen >/dev/null || { echo "Install XcodeGen (brew install xcodegen)." >&2; exit 1; }
xcodebuild -version
xcodegen version
test -s Package.resolved || { echo "Missing Package.resolved" >&2; exit 1; }
xcodegen generate
lock=Kokpit.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
mkdir -p "$(dirname "$lock")"
cp Package.resolved "$lock"

derived="$PWD/.build"
options=(-project Kokpit.xcodeproj -scheme Kokpit -derivedDataPath "$derived"
         -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates)
xcodebuild -resolvePackageDependencies "${options[@]}"
cmp Package.resolved "$lock"

if [[ "$mode" == setup ]]; then
    echo "Ready. Open Kokpit.xcodeproj and select the Kokpit scheme. See README.md for SwiftTerm approval."
    exit 0
fi
if [[ "$mode" == --test-reviewed ]]; then
    # This flag covers ALL plug-ins. Refuse a changed graph or modified checkouts.
    /usr/bin/python3 Scripts/check-reviewed-packages.py "$derived/SourcePackages/checkouts"
    options+=(-skipPackagePluginValidation)
fi
xcodebuild build-for-testing "${options[@]}" -destination 'platform=macOS' CODE_SIGN_IDENTITY=- || {
    status=$?
    if [[ "$mode" == --test ]]; then
        echo "If SwiftTermBuildInfoPlugin validation failed, open Kokpit.xcodeproj, review the plug-in in Xcode and enable it before retrying. See README.md." >&2
    fi
    exit "$status"
}
cmp Package.resolved "$lock"
/usr/bin/python3 Scripts/run-mac-tests.py "$derived"

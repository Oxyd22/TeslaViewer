#!/bin/zsh
# Aufruf: scripts/test.sh [unit|ui|all|coverage|release]   Standard: unit
# Gibt nur Warnungen, Fehler und Ergebnisse aus. Vollständige Logs: build/logs
cd "${0:A:h}/.." || exit 1
mode=${1:-unit}
mkdir -p build/logs
common=(-project TeslaViewer.xcodeproj -scheme TeslaViewer -destination 'platform=macOS,arch=arm64')
if [[ $mode == coverage ]]; then
  # In der Sandbox kann der Testhost keine Messdaten schreiben.
  common+=(-derivedDataPath build/dd-coverage -enableCodeCoverage YES ENABLE_APP_SANDBOX=NO)
else
  common+=(-derivedDataPath build/dd)
fi

if [[ $mode == release ]]; then
  action=(build -configuration Release)
else
  action=(build-for-testing)
fi
xcodebuild $action $common > build/logs/build.log 2>&1
result=$?
grep -E '(warning|error):' build/logs/build.log | grep -v appintentsmetadataprocessor | sort -u
(( result )) && { echo "BUILD FEHLGESCHLAGEN"; exit $result }

run() {  # Name, Testziel
  local name=${1:?} target=${2:?} code
  # xcodebuild überschreibt kein vorhandenes Ergebnis.
  rm -rf "build/logs/${name:?}.xcresult"
  xcodebuild test-without-building $common -collect-test-diagnostics never -only-testing:$target \
    -resultBundlePath "build/logs/$name.xcresult" > "build/logs/$name.log" 2>&1
  code=$?
  grep -E 'error:|✘|Test run with|Executed [1-9]' "build/logs/$name.log" | sort -u
  echo "$name: $([[ $code == 0 ]] && echo OK || echo FEHLGESCHLAGEN)"
  return $code
}

# Nacheinander: Das Fenster des Unit-Testhosts würde Klicks der UI-Tests abfangen.
case $mode in
  release) echo "release: OK" ;;
  unit) run unit TeslaViewerTests ;;
  ui) run ui TeslaViewerUITests ;;
  all) run unit TeslaViewerTests; unit=$?; run ui TeslaViewerUITests && (( unit == 0 )) ;;
  coverage) run coverage TeslaViewerTests && xcrun xccov view --report \
    --files-for-target "Dashcam Grid Viewer.app" build/logs/coverage.xcresult ;;
  *) echo "unbekannt: $mode"; exit 2 ;;
esac

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library \
  Tests/ColorChecks.swift Luma/Swift/{Grading,Project,ColorScience,LocalAdjustments,Retouch,PhotoSettings,DevelopmentMath,ColorProfiles,EditingControls,CropBounds}.swift \
  -o .build/test-editor
.build/test-editor

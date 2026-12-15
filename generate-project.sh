#!/bin/bash
set -euo pipefail

echo "Installing XcodeGen..."
brew install xcodegen

echo "Generating NEXT NEWS Xcode project..."
xcodegen generate --spec project.yml

echo "Checking generated project..."
test -d NextNews.xcodeproj

echo "NEXT NEWS Xcode project generated successfully."

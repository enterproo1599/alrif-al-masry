#!/bin/bash
# Flutter Web Build Script
# Run this on an x64 machine with Flutter SDK installed

set -e

echo "========================================="
echo "Al-Rif Al-Masry - Flutter Web Build"
echo "========================================="

cd /root/workspace/apps/app

echo "1. Getting dependencies..."
flutter pub get

echo "2. Generating Drift code..."
dart run build_runner build --delete-conflicting-outputs

echo "3. Analyzing code..."
flutter analyze

echo "4. Running tests..."
flutter test

echo "5. Building web (release)..."
flutter build web --release --web-renderer canvaskit

echo ""
echo "========================================="
echo "Build complete!"
echo "Output: build/web/"
echo ""
echo "To test locally:"
echo "  cd build/web && python3 -m http.server 8080"
echo "  Then open http://localhost:8080"
echo "========================================="
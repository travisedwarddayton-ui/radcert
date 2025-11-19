#!/bin/bash
set -e

echo "🔧 Installing Flutter..."
# Check if Flutter is already installed
if ! command -v flutter &> /dev/null; then
    echo "📦 Downloading Flutter 3.35.4..."
    git clone https://github.com/flutter/flutter.git -b 3.35.4 /opt/flutter
    export PATH="/opt/flutter/bin:$PATH"
fi

echo "✅ Flutter version:"
flutter --version

echo "📦 Getting Flutter dependencies..."
flutter pub get

echo "🏗️ Building Flutter web app..."
flutter build web --release \
    --dart-define=flutter.inspector.structuredErrors=false \
    --dart-define=debugShowCheckedModeBanner=false

echo "✅ Build complete! Output in build/web/"
ls -la build/web/

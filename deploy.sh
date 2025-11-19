#!/bin/bash
# Emergency Deployment Script for RadCert DICOM Viewer
# This bypasses Firebase App Hosting and deploys directly

set -e  # Exit on error

echo "🚀 RadCert Emergency Deployment Script"
echo "========================================"
echo ""

# Step 1: Check if we're in the right directory
if [ ! -f "pubspec.yaml" ]; then
    echo "❌ Error: Not in Flutter project directory"
    echo "Please run this script from the radcert project root"
    exit 1
fi

# Step 2: Pull latest code
echo "📥 Step 1/5: Pulling latest code from GitHub..."
git pull origin main
echo "✅ Code updated"
echo ""

# Step 3: Verify the fix is present
echo "🔍 Step 2/5: Verifying bug fix is present..."
if grep -q "static const String _sandboxBaseUrl = " lib/config/api_config.dart; then
    if grep "static const String _sandboxBaseUrl = " lib/config/api_config.dart | grep -q "https://"; then
        echo "❌ Error: Bug still present - _sandboxBaseUrl still has https:// prefix"
        echo "Expected: 'igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai'"
        echo "Make sure you have commit a1a2a47 or later"
        exit 1
    else
        echo "✅ Bug fix verified - URLs will be correct"
    fi
else
    echo "⚠️  Warning: Could not verify api_config.dart"
fi
echo ""

# Step 4: Build Flutter web
echo "🔨 Step 3/5: Building Flutter web (this takes ~2 minutes)..."
flutter pub get
flutter build web --release
echo "✅ Build complete"
echo ""

# Step 5: Verify build output
echo "🔍 Step 4/5: Verifying build output..."
if [ ! -f "build/web/main.dart.js" ]; then
    echo "❌ Error: Build failed - main.dart.js not found"
    exit 1
fi

OLD_URL_COUNT=$(grep -c "your-production-backend" build/web/main.dart.js || true)
if [ "$OLD_URL_COUNT" -gt 0 ]; then
    echo "❌ Error: Build still contains old URLs (your-production-backend)"
    echo "Found $OLD_URL_COUNT occurrences"
    exit 1
fi

NEW_URL_CHECK=$(grep -o "8080-igw9baqavkkwm9ak1zoyy" build/web/main.dart.js | head -1 || true)
if [ -z "$NEW_URL_CHECK" ]; then
    echo "❌ Error: Build does not contain expected sandbox URLs"
    exit 1
fi

echo "✅ Build verified - correct URLs present"
echo ""

# Step 6: Deploy to Firebase
echo "🚀 Step 5/5: Deploying to Firebase Hosting..."
echo "This will deploy to: https://radcert--radiology-22255.europe-west4.hosted.app/"
echo ""
firebase deploy --only hosting --project radiology-22255

echo ""
echo "✅ Deployment complete!"
echo ""
echo "🎉 SUCCESS! Your app is now live with the correct backend URLs!"
echo ""
echo "📋 Next steps:"
echo "1. Open: https://radcert--radiology-22255.europe-west4.hosted.app/"
echo "2. Hard refresh: Ctrl+Shift+R (or Cmd+Shift+R on Mac)"
echo "3. Check console - should see NO 'your-production-backend.com' errors"
echo "4. Test features: Upload DICOM, use measurements, run AI analysis"
echo ""
echo "If you still see old errors, clear browser cache completely and try again."

#!/usr/bin/env python3
"""
Quick Deploy Script for RadCert DICOM Viewer
This script automates the entire deployment process
"""

import subprocess
import sys
import os

def run_command(cmd, description):
    """Run a shell command and handle errors"""
    print(f"\n{'='*60}")
    print(f"🔧 {description}")
    print(f"{'='*60}")
    print(f"Running: {cmd}\n")
    
    result = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    
    if result.returncode != 0:
        print(f"❌ Error: {description} failed!")
        print(f"Error output: {result.stderr}")
        return False
    
    print(result.stdout)
    print(f"✅ {description} succeeded!")
    return True

def main():
    print("""
╔═══════════════════════════════════════════════════════════════╗
║       RadCert DICOM Viewer - Quick Deploy Script             ║
║                                                               ║
║  This will deploy your Flutter app to Firebase Hosting       ║
║  with the correct sandbox backend URLs                       ║
╚═══════════════════════════════════════════════════════════════╝
    """)
    
    # Check if we're in the right directory
    if not os.path.exists('pubspec.yaml'):
        print("❌ Error: Not in a Flutter project directory!")
        print("Please run this script from the radcert project root")
        sys.exit(1)
    
    # Step 1: Pull latest code
    if not run_command('git pull origin main', 'Pull latest code from GitHub'):
        print("\n⚠️  Git pull failed. Continuing with local code...")
    
    # Step 2: Verify the fix is present
    print("\n" + "="*60)
    print("🔍 Verifying bug fix is present...")
    print("="*60)
    
    result = subprocess.run(
        'grep "static const String _sandboxBaseUrl" lib/config/api_config.dart',
        shell=True,
        capture_output=True,
        text=True
    )
    
    if 'https://' in result.stdout:
        print("❌ ERROR: Bug still present in api_config.dart!")
        print("The _sandboxBaseUrl should NOT contain 'https://'")
        print("\nExpected: 'igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai'")
        print(f"Found: {result.stdout.strip()}")
        print("\nPlease ensure you have commit a1a2a47 or later")
        sys.exit(1)
    else:
        print("✅ Bug fix verified - URLs will be correct")
    
    # Step 3: Install dependencies
    if not run_command('flutter pub get', 'Install Flutter dependencies'):
        sys.exit(1)
    
    # Step 4: Build Flutter web
    if not run_command('flutter build web --release', 'Build Flutter web (this takes ~2 minutes)'):
        sys.exit(1)
    
    # Step 5: Verify build output
    print("\n" + "="*60)
    print("🔍 Verifying build output...")
    print("="*60)
    
    if not os.path.exists('build/web/main.dart.js'):
        print("❌ Error: Build output not found!")
        sys.exit(1)
    
    # Check for old URLs in build
    result = subprocess.run(
        'grep -c "your-production-backend" build/web/main.dart.js || echo "0"',
        shell=True,
        capture_output=True,
        text=True
    )
    
    old_url_count = int(result.stdout.strip())
    if old_url_count > 0:
        print(f"❌ Error: Build contains {old_url_count} occurrences of old URLs!")
        print("The build still has 'your-production-backend' references")
        sys.exit(1)
    
    # Check for new URLs
    result = subprocess.run(
        'grep -o "8080-igw9baqavkkwm9ak1zoyy" build/web/main.dart.js | head -1 || echo ""',
        shell=True,
        capture_output=True,
        text=True
    )
    
    if not result.stdout.strip():
        print("❌ Error: Build does not contain expected sandbox URLs!")
        sys.exit(1)
    
    print("✅ Build verified - contains correct sandbox URLs")
    
    # Step 6: Deploy to Firebase
    print("\n" + "="*60)
    print("🚀 Ready to deploy to Firebase Hosting")
    print("="*60)
    print("\nThis will deploy to: https://radcert--radiology-22255.europe-west4.hosted.app/")
    
    response = input("\nProceed with deployment? (y/n): ")
    if response.lower() != 'y':
        print("Deployment cancelled.")
        sys.exit(0)
    
    if not run_command('firebase deploy --only hosting --project radiology-22255', 'Deploy to Firebase Hosting'):
        print("\n❌ Deployment failed!")
        print("\nTroubleshooting:")
        print("1. Make sure you're logged in: firebase login")
        print("2. Verify you have access to project: firebase projects:list")
        print("3. Check Firebase configuration: cat .firebaserc")
        sys.exit(1)
    
    # Success!
    print("""
    
╔═══════════════════════════════════════════════════════════════╗
║                    🎉 DEPLOYMENT SUCCESS! 🎉                  ║
╚═══════════════════════════════════════════════════════════════╝

✅ Your app has been deployed successfully!

🔗 URL: https://radcert--radiology-22255.europe-west4.hosted.app/

📋 Next steps:
1. Open the URL above in your browser
2. Hard refresh: Ctrl+Shift+R (Windows) or Cmd+Shift+R (Mac)
3. Check console - should see NO 'your-production-backend.com' errors
4. Test features:
   - Upload DICOM file
   - Use measurement tools
   - Run AI analysis

🎯 Expected results:
- ✅ No console errors
- ✅ All API calls go to igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai
- ✅ All features working

If you still see old errors after hard refresh:
- Clear browser cache completely
- Try in incognito/private window
- Unregister service worker (DevTools > Application > Service Workers)

╔═══════════════════════════════════════════════════════════════╗
║  Deployment complete! Your app is now live with the fix! 🚀  ║
╚═══════════════════════════════════════════════════════════════╝
    """)

if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        print("\n\nDeployment cancelled by user.")
        sys.exit(0)
    except Exception as e:
        print(f"\n❌ Unexpected error: {e}")
        sys.exit(1)

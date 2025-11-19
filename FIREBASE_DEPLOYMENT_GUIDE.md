# Firebase Deployment Guide for RadCert Flutter Web App

## 🚀 Quick Deployment Process

### Prerequisites
- Flutter app already built and in `build/web/` directory
- All changes committed to git
- Firebase project: `radology-22255`
- GitHub repository: `travisedwarddayton-ui/radcert`

### Deployment Steps

1. **Build Flutter Web (if needed)**
   ```bash
   cd /home/user/flutter_app
   flutter build web --release \
     --dart-define=flutter.inspector.structuredErrors=false \
     --dart-define=debugShowCheckedModeBanner=false
   ```

2. **Commit Changes**
   ```bash
   git add -A
   git commit -m "Your commit message here"
   ```

3. **Push to GitHub (triggers automatic Firebase deployment)**
   ```bash
   git push origin main
   ```

4. **Monitor Deployment**
   - Go to: https://console.firebase.google.com/project/radiology-22255/apphosting
   - Watch build progress
   - Get deployment URL when complete

---

## 📋 Deployment Architecture

### How It Works

```
GitHub Push → Firebase App Hosting → Builds Container → Deploys App
```

**Deployment Flow:**
1. Code pushed to GitHub main branch
2. Firebase detects commit via webhook
3. Firebase builds using `package.json` (Node.js detection)
4. Installs Express.js dependency
5. Runs `server.js` to serve pre-built Flutter web files
6. Deploys to Firebase App Hosting URL

### Key Files for Deployment

#### **package.json** - Node.js Configuration
```json
{
  "name": "radcert-flutter-web",
  "version": "1.0.0",
  "main": "server.js",
  "scripts": {
    "build": "echo 'Flutter app should be pre-built. Using existing build/web directory.'",
    "start": "node server.js"
  },
  "engines": {
    "node": ">=18.0.0"
  },
  "dependencies": {
    "express": "^4.18.2"
  }
}
```

#### **server.js** - Express Server
- Serves static files from `build/web/`
- Enables CORS headers
- SPA routing support (all routes → index.html)
- Cache-Control for static assets
- Runs on port 8080 (Firebase default)

#### **firebase.json** - Firebase Hosting Config
```json
{
  "hosting": {
    "public": "build/web",
    "rewrites": [{"source": "**", "destination": "/index.html"}]
  }
}
```

#### **.firebaserc** - Project Configuration
```json
{
  "projects": {
    "default": "radiology-22255"
  }
}
```

#### **Dockerfile** - Container Build (Alternative)
Multi-stage build:
- Stage 1: Build Flutter web with Flutter 3.35.4
- Stage 2: Serve with nginx alpine

#### **cloudbuild.yaml** - Cloud Build Config (Alternative)
Defines build steps for Google Cloud Build

---

## 📦 Pre-Built Files Included in Git

**IMPORTANT:** Unlike typical projects, `build/web/` is **included in git** for Firebase deployment.

### .gitignore Configuration
```gitignore
/build/
# IMPORTANT: Include build/web for Firebase deployment
!/build/web/
```

### Pre-Built Files (~177K lines, 37 files):
- `main.dart.js` - Flutter application code (2.6MB)
- `flutter.js`, `flutter_bootstrap.js` - Flutter framework
- `canvaskit/` - Skia rendering engine (WASM files)
- `assets/` - App assets, fonts, icons
- `index.html` - Entry point
- `manifest.json` - PWA manifest

---

## 🔄 Updating Deployment

### When Code Changes:

1. **Make changes to Flutter code**
2. **Rebuild Flutter web:**
   ```bash
   cd /home/user/flutter_app
   flutter build web --release \
     --dart-define=flutter.inspector.structuredErrors=false \
     --dart-define=debugShowCheckedModeBanner=false
   ```

3. **Commit and push:**
   ```bash
   git add -A
   git commit -m "Update: [describe changes]"
   git push origin main
   ```

4. **Deployment triggers automatically**

### When Only UI Changes:
- Same process - rebuild, commit, push

### When Adding Dependencies:
1. Update `pubspec.yaml`
2. Run `flutter pub get`
3. Rebuild web
4. Commit and push

---

## 🐛 Troubleshooting

### Build Fails - "package.json not found"
**Fix:** Ensure `package.json` exists in project root and is committed

### Build Fails - "Cannot find build/web"
**Fix:** 
```bash
flutter build web --release
git add -f build/web/
git commit -m "Update build"
git push origin main
```

### Deployment Succeeds but App Doesn't Load
**Check:**
1. Firebase Console → App Hosting → Check deployment URL
2. Browser console for JavaScript errors
3. Network tab for failed resource loads

### CORS Errors
**Fix:** Already configured in `server.js` - check if server is running

### Port Conflicts
- Firebase expects port 8080
- Configured in `server.js`: `const PORT = process.env.PORT || 8080;`

---

## 📊 Deployment Checklist

Before pushing to deploy:

- [ ] Flutter web build exists: `ls build/web/index.html`
- [ ] Changes committed: `git status`
- [ ] On main branch: `git branch`
- [ ] package.json present: `ls package.json`
- [ ] server.js present: `ls server.js`
- [ ] firebase.json present: `ls firebase.json`

---

## 🌐 Firebase Console Links

- **Project Overview:** https://console.firebase.google.com/project/radiology-22255
- **App Hosting Builds:** https://console.firebase.google.com/project/radiology-22255/apphosting
- **Hosting:** https://console.firebase.google.com/project/radiology-22255/hosting

---

## 📝 Notes

- **Flutter Version:** 3.35.4 (locked)
- **Dart Version:** 3.9.2 (locked)
- **Node Version:** >=18.0.0
- **Build Directory:** `build/web/` (included in git)
- **Deployment Trigger:** Push to `main` branch
- **Deployment Time:** ~2-5 minutes typically

---

## 🔐 Security Considerations

- Pre-built files are in git (public repository)
- GCP credentials in `/opt/flutter/firebase-admin-sdk.json` (not in git)
- Upload proxy uses service account authentication
- CORS enabled for all origins (production consideration)

---

## 💡 Alternative Deployment Methods

### Manual Firebase Hosting Deploy
```bash
# Install Firebase CLI
npm install -g firebase-tools

# Login
firebase login

# Deploy
firebase deploy --only hosting --project radiology-22255
```

### Docker Deploy
```bash
# Build Docker image
docker build -t radcert-web .

# Run locally
docker run -p 8080:8080 radcert-web
```

---

**Last Updated:** 2025-11-19
**Version:** 1.0.0

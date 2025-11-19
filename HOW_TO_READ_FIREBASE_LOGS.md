# How to Read Firebase App Hosting Build Logs

## 🔍 What to Look For in the Logs

When viewing Firebase App Hosting logs at:
https://console.firebase.google.com/u/0/project/radiology-22255/apphosting/backends/radcert/locations/europe-west4/logs?time=24h

### **1. Find the Latest Build**

Look for the most recent build entry. It should show:
```
Build: radcert-build-2025-11-19-XXX
Status: Success/Failed
Time: 15:35:XX UTC (or later)
```

### **2. Check Which Commit Was Built**

In the build logs, look for lines like:
```
Cloning repository: https://github.com/travisedwarddayton-ui/radcert.git
Checking out commit: XXXXXXX
```

**What you need to verify:**
- Is it commit `a1a2a47`? ✅ **This is the FIX!**
- Is it commit `3e2a149`? ❌ **This has the bug (double https://)**
- Is it commit `6fb0332`? ❌ **This is even older (environment switching)**

### **3. Look for Build Errors**

Search the logs for:
- ❌ `Error:`
- ❌ `Failed:`
- ❌ `Exception:`
- ✅ `Build succeeded`
- ✅ `Deployment successful`

### **4. Check the Build Steps**

You should see these steps in order:
```
1. Cloning repository...
2. Checking out commit...
3. Building Docker image...
4. Running: flutter pub get
5. Running: flutter build web --release
6. Creating nginx container...
7. Deploying to Cloud Run...
8. Service ready: radcert
```

### **5. Verify the Deployment**

At the end of the logs, look for:
```
✓ Service deployed successfully
✓ Revision: radcert-build-2025-11-19-XXX
✓ URL: https://t-80832730---radcert-5ctishp4cq-ez.a.run.app/
```

---

## 🎯 What You're Looking For

### **BEST CASE** (Fix is deployed):
```
✅ Commit: a1a2a47 🐛 Fix malformed sandbox backend URLs
✅ Build: Success
✅ Deployment: Success
✅ Time: After 14:30 UTC
```

### **CURRENT CASE** (Bug still deployed):
```
❌ Commit: 3e2a149 Configure production to use sandbox backends temporarily
❌ Build: Success (but wrong code)
❌ Deployment: Success (but serves buggy code)
❌ Time: 15:35 UTC
```

---

## 📋 How to Interpret What You See

### **Scenario 1: Latest build is from commit `a1a2a47`**
**Status**: ✅ **Fix is deployed!**
**Action**: Clear your browser cache completely and test again
**Expected**: No more `your-production-backend.com` errors

### **Scenario 2: Latest build is from commit `3e2a149` or older**
**Status**: ❌ **Firebase App Hosting is broken**
**Action**: **MUST deploy manually from local machine**
**Reason**: Firebase isn't picking up new commits

### **Scenario 3: Build is failing**
**Status**: ❌ **Build errors in logs**
**Action**: Read error messages and fix code issues
**Common errors**:
- Dependency issues: `flutter pub get` failed
- Compilation errors: `flutter build web` failed
- Docker errors: `COPY` command failed

---

## 🔧 Commands to Check from Logs

### **Find Commit Hash**
Look for a line like:
```
HEAD is now at a1a2a47 🐛 Fix malformed sandbox backend URLs
```
OR
```
Checking out commit a1a2a47...
```

### **Find Build Status**
Look for:
```
✓ Build completed successfully
```
OR
```
✗ Build failed: <error message>
```

### **Find Deployment Status**
Look for:
```
Deployment successful
Service URL: https://...
```

---

## 🚨 If You See Old Commit in Logs

If the logs show Firebase is building from an **old commit** (not `a1a2a47`), this means:

1. **Firebase App Hosting is cached** - Not detecting new commits
2. **GitHub integration is broken** - Not pulling latest code
3. **Manual deployment required** - Firebase App Hosting unreliable

**SOLUTION**: Deploy manually from local machine:
```bash
cd radcert
git pull origin main
flutter build web --release
firebase deploy --only hosting --project radiology-22255
```

---

## 📊 Example of Good Build Logs

```
[2025-11-19 15:40:00] Starting build for radcert...
[2025-11-19 15:40:02] Cloning https://github.com/travisedwarddayton-ui/radcert.git
[2025-11-19 15:40:05] Checking out commit a1a2a47
[2025-11-19 15:40:06] HEAD is now at a1a2a47 🐛 Fix malformed sandbox backend URLs
[2025-11-19 15:40:10] Building Docker image...
[2025-11-19 15:40:30] Step 1/10: FROM ghcr.io/cirruslabs/flutter:3.35.4
[2025-11-19 15:41:00] Step 5/10: RUN flutter pub get
[2025-11-19 15:42:00] Step 7/10: RUN flutter build web --release
[2025-11-19 15:47:00] ✓ Built build/web
[2025-11-19 15:47:30] Step 10/10: EXPOSE 8080
[2025-11-19 15:48:00] ✓ Docker image built successfully
[2025-11-19 15:48:30] Deploying to Cloud Run...
[2025-11-19 15:49:00] ✓ Revision radcert-build-2025-11-19-012 deployed
[2025-11-19 15:49:10] ✓ Service ready at: https://radcert--radiology-22255.europe-west4.hosted.app/
```

---

## 💡 Quick Diagnosis

**Ask yourself these questions while reading the logs:**

1. **What commit hash is shown in the logs?**
   - If `a1a2a47` or `e4b41bf` → ✅ Good!
   - If `3e2a149` or older → ❌ Firebase using old code

2. **Did the build complete successfully?**
   - If yes → Check what commit was built
   - If no → Read error messages

3. **When was the build started?**
   - After 14:30 UTC → Should have the fix
   - Before 14:30 UTC → Definitely has the bug

4. **Is there a newer build after 15:35?**
   - Yes → Check if it's from commit `a1a2a47`
   - No → Firebase hasn't detected new commits

---

## 🎯 What to Tell Me

After reading the logs, please share:

1. **Latest build commit hash**: (e.g., `a1a2a47`)
2. **Build status**: Success or Failed
3. **Build time**: (e.g., 15:40 UTC)
4. **Any error messages**: (copy exact error text)

This will help me determine the exact issue and next steps!

---

**Remember**: If Firebase is building from an old commit, manual deployment is the ONLY solution that will work reliably.

# Thumbnail Storage Strategy - RadCert

## 📁 **Recommended Approach: Same Bucket with Patient Folder Organization**

### Storage Structure

```
GCP Storage Bucket: dicom-eu (europe-southwest1)

dicom-eu/
├── John_Doe/
│   ├── CT/
│   │   ├── dicom_1732024567890_chest_scan.dcm      ← Original DICOM (12MB)
│   │   ├── thumb_dicom_1732024567890_chest_scan.png ← Thumbnail (45KB) ✨
│   │   ├── dicom_1732024578901_abdomen.dcm
│   │   └── thumb_dicom_1732024578901_abdomen.png    ✨
│   ├── XR/
│   │   ├── dicom_1732024589012_hand.dcm
│   │   └── thumb_dicom_1732024589012_hand.png       ✨
│   └── MRI/
│       ├── dicom_1732024599123_brain.dcm
│       └── thumb_dicom_1732024599123_brain.png      ✨
│
├── Jane_Smith/
│   ├── CT/
│   │   ├── dicom_1732024601234_spine.dcm
│   │   └── thumb_dicom_1732024601234_spine.png      ✨
│   └── XR/
│       ├── dicom_1732024611345_chest.dcm
│       └── thumb_dicom_1732024611345_chest.png      ✨
│
└── Michael_Johnson/
    └── MRI/
        ├── dicom_1732024621456_knee.dcm
        └── thumb_dicom_1732024621456_knee.png       ✨
```

---

## 🎯 **Naming Convention**

### Original DICOM Files:
```
Format: {patient_name}/{modality}/dicom_{timestamp}_{original_filename}.dcm

Examples:
- John_Doe/CT/dicom_1732024567890_chest_scan.dcm
- Jane_Smith/XR/dicom_1732024601234_hand.dcm
```

### Thumbnail Files:
```
Format: {patient_name}/{modality}/thumb_dicom_{timestamp}_{original_filename}.png

Examples:
- John_Doe/CT/thumb_dicom_1732024567890_chest_scan.png
- Jane_Smith/XR/thumb_dicom_1732024601234_hand.png
```

**Key Pattern:**
- Same directory as original DICOM
- Same filename with `thumb_` prefix
- Extension changed to `.png`

---

## ✅ **Benefits of This Approach**

### 1. **Organizational Benefits**
✅ Patient data stays together (DICOM + thumbnail in same folder)
✅ Easy to understand folder structure
✅ Natural data hierarchy: Patient → Modality → Files

### 2. **Access Control Benefits**
✅ Same permissions for DICOM and thumbnail (inherit from folder)
✅ Delete patient folder = all data removed (DICOM + thumbnails)
✅ Simpler HIPAA/GDPR compliance (data locality)

### 3. **Performance Benefits**
✅ Predictable thumbnail path (no lookup needed)
✅ Can list thumbnails by patient easily
✅ CDN can cache both DICOM and thumbnails with same rules

### 4. **Developer Benefits**
✅ Simple path construction: `thumb_{original_filename}.png`
✅ No cross-bucket operations
✅ Easier debugging (everything in one place)

---

## 🔄 **Upload Flow with Automatic Thumbnail Generation**

### Current Upload Process:
```
1. User selects DICOM file
2. Flutter sends to upload proxy (port 8080)
3. Proxy uploads to GCP: patient/modality/dicom_*.dcm
4. Done ❌ (no thumbnail)
```

### New Upload Process with Thumbnails:
```
1. User selects DICOM file
2. Flutter sends to upload proxy (port 8080)
3. Proxy uploads original DICOM to GCP
   → patient/modality/dicom_1732024567890_chest.dcm ✅
4. Proxy generates thumbnail (400x400px PNG)
5. Proxy uploads thumbnail to GCP
   → patient/modality/thumb_dicom_1732024567890_chest.png ✅
6. Proxy returns both URLs in response
7. Done ✅
```

**Upload Time Impact:**
- Before: ~2-3 seconds
- After: ~3-4 seconds (+1 second for thumbnail generation)
- **Trade-off:** Worth it for instant thumbnail loading later!

---

## 📊 **File Size Comparison**

### Typical File Sizes:

| File Type | Size | Notes |
|-----------|------|-------|
| Original DICOM | 5-50 MB | Full medical image with metadata |
| Thumbnail PNG (400x400) | 30-80 KB | Optimized with compression level 9 |
| Thumbnail JPEG (400x400) | 10-30 KB | If using JPEG instead of PNG |

### Storage Cost Impact:

**Before (DICOM only):**
```
100 patients × 10 studies each = 1,000 DICOM files
1,000 files × 20 MB average = 20 GB storage
Cost: ~$0.40/month (europe-southwest1 standard storage)
```

**After (DICOM + Thumbnails):**
```
1,000 DICOM files = 20 GB
1,000 thumbnails × 50 KB = 50 MB
Total: 20.05 GB
Cost: ~$0.40/month (negligible increase)
```

**Conclusion:** Thumbnails add <1% to storage costs! 💰

---

## 🚀 **Implementation**

### File Created:
`/home/user/scripts/upload_proxy_with_thumbnails.py`

### Key Features:
1. **Automatic Thumbnail Generation**
   - Generates 400x400px PNG thumbnail
   - Uses LANCZOS resampling (high quality)
   - PNG compression level 9 (small file size)

2. **Dual Upload**
   - Uploads original DICOM to GCP
   - Uploads thumbnail to same patient folder
   - Returns both URLs in response

3. **Response Format**
   ```json
   {
     "success": true,
     "url": "https://storage.googleapis.com/dicom-eu/John_Doe/CT/dicom_1732024567890_chest.dcm",
     "thumbnail_url": "https://storage.googleapis.com/dicom-eu/John_Doe/CT/thumb_dicom_1732024567890_chest.png",
     "filename": "John_Doe/CT/dicom_1732024567890_chest.dcm",
     "thumbnail_filename": "John_Doe/CT/thumb_dicom_1732024567890_chest.png",
     "patient_name": "John_Doe",
     "modality": "CT"
   }
   ```

4. **List Endpoint Enhancement**
   - Automatically generates thumbnail URL for each file
   - Filters out thumbnails from listing (shows only DICOM files)
   - Returns `thumbnail_url` field for direct access

---

## 🔄 **Migration Strategy for Existing Files**

If you have existing DICOM files without thumbnails:

### Option 1: Generate on First Access (Lazy Generation)
```
When thumbnail requested:
1. Check if thumb_{filename}.png exists
2. If exists → serve it
3. If not exists → generate, upload, then serve
4. Next request → instant (thumbnail already exists)
```

### Option 2: Batch Generation Script
```python
# Script to generate thumbnails for all existing DICOM files
for each dicom_file in bucket:
    if not exists(thumbnail_for(dicom_file)):
        thumbnail = generate_thumbnail(dicom_file)
        upload_thumbnail(thumbnail)
```

### Recommendation:
Use **Option 1 (Lazy Generation)** - simpler and automatic!

---

## 🔍 **Flutter Client Updates Needed**

### Current Flutter Code:
```dart
// Downloads full DICOM and generates thumbnail on backend
final thumbnail = await _thumbnailService.generateThumbnail(
  gcpUrl: image.gcpUrl!,
  size: 400,
);
```

### Updated Flutter Code:
```dart
// Directly download pre-generated thumbnail
final thumbnailUrl = image.thumbnailUrl ?? image.gcpUrl!;

if (image.thumbnailUrl != null) {
  // Use pre-generated thumbnail (fast)
  final response = await http.get(Uri.parse(image.thumbnailUrl!));
  _thumbnailBytes = response.bodyBytes;
} else {
  // Fallback: generate thumbnail on-demand (legacy files)
  _thumbnailBytes = await _thumbnailService.generateThumbnail(
    gcpUrl: image.gcpUrl!,
    size: 400,
  );
}
```

---

## 📈 **Performance Impact**

### Before (On-Demand Generation):
```
User opens home screen
  → 10 thumbnail requests
    → Each downloads 15MB DICOM
    → Each processes and generates thumbnail
    → Total: 150MB downloaded
    → Time: 30 seconds (3 seconds per thumbnail)
```

### After (Pre-Generated):
```
User opens home screen
  → 10 thumbnail requests
    → Each downloads 50KB PNG thumbnail
    → No processing needed
    → Total: 500KB downloaded
    → Time: 1-2 seconds (0.1-0.2 seconds per thumbnail)
```

**Result:**
- ✅ **15x faster** loading time
- ✅ **99.7% less** bandwidth usage
- ✅ **15x less** backend CPU usage

---

## 🔐 **Security Considerations**

### Access Control:
- Thumbnails inherit GCP IAM permissions from bucket
- Same authentication required as DICOM files
- No public access (unless specifically enabled)

### Data Privacy:
- Thumbnails contain medical images (PHI/PII)
- Must be treated with same security as DICOM
- HIPAA/GDPR compliance maintained

### Recommendation:
- Keep thumbnails private (require authentication)
- Use signed URLs if temporary public access needed
- Consider watermarking thumbnails if shared externally

---

## 💡 **Alternative Storage Options (Not Recommended)**

### Separate Bucket:
```
dicom-eu/                    dicom-eu-thumbnails/
├── Patient/Study/file.dcm   ├── Patient/Study/thumb.png
```

**Pros:** Separate lifecycle policies
**Cons:** More complex, two buckets to manage

### Database Storage:
```
Store thumbnails as base64 in Firestore
```

**Pros:** Query by thumbnail metadata
**Cons:** Firestore 1MB document limit, expensive storage

### CDN-Only Storage:
```
Generate thumbnails on-the-fly, cache in CDN
```

**Pros:** No storage needed
**Cons:** First load still slow, CDN costs

---

## ✅ **Deployment Checklist**

- [ ] Stop current upload proxy: `pkill -f upload_proxy_server.py`
- [ ] Start new proxy: `python3 upload_proxy_with_thumbnails.py &`
- [ ] Upload test DICOM file
- [ ] Verify both DICOM and thumbnail uploaded to GCP
- [ ] Check thumbnail URL works: `curl {thumbnail_url}`
- [ ] Update Flutter to use thumbnail URLs
- [ ] Test performance improvement

---

## 📝 **Summary**

**Storage Strategy:** Same bucket (dicom-eu), patient folder organization

**Structure:**
```
patient_name/modality/dicom_*.dcm      ← Original
patient_name/modality/thumb_*.png      ← Thumbnail
```

**Benefits:**
- ✅ 15x faster loading
- ✅ 99.7% less bandwidth
- ✅ Organized by patient
- ✅ Simple path logic
- ✅ <1% storage cost increase

**Next Step:** Deploy `upload_proxy_with_thumbnails.py`

---

**Last Updated:** 2025-11-19
**Status:** Ready for deployment

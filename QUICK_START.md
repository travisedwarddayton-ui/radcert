# RadCert DICOM Viewer - Quick Start Guide

## 🚀 Access the Application

**Live Web Application:** https://5060-igw9baqavkkwm9ak1zoyy-de59bda9.sandbox.novita.ai

## 📖 How to Use

### Step 1: Upload a DICOM File

1. **Open the application** in your web browser
2. **Click** the "Select DICOM File" button on the home screen
3. **Choose a file** from your computer:
   - DICOM files (.dcm, .dicom)
   - Standard images (.png, .jpg, .jpeg)
4. **Wait** for the upload to complete
5. The file will appear in the gallery below

### Step 2: View and Analyze Images

1. **Click** on any uploaded image card in the gallery
2. The viewer screen will open with the following features:
   - **Main Image Display:** High-quality rendering on black background
   - **Brightness/Contrast Controls:** Adjust using sliders at the top
   - **Pathology Panel:** Right sidebar for findings and annotations

### Step 3: Detect Pathologies

1. In the viewer screen, locate the "Pathology Detection" panel on the right
2. **Click** the "Detect" button to run automated pathology detection
3. Detected findings will appear as cards with:
   - Finding type (e.g., Nodule, Opacity)
   - Detailed description
   - Severity level (color-coded)
   - Confidence score

### Step 4: Add Manual Annotations

1. **Click** "Add Manual Annotation" button at the bottom of the pathology panel
2. **Fill in** the annotation form:
   - Finding Type (e.g., Mass, Calcification)
   - Description (detailed observation)
   - Severity (Mild, Moderate, Severe, Critical)
3. **Click** "Add" to save the annotation
4. The annotation will appear in the pathology list

### Step 5: View Metadata

1. **Click** the info icon (ℹ️) in the top-right of the viewer
2. A dialog will show:
   - File information
   - Upload date and time
   - Storage URL
   - DICOM metadata (if available)
   - Image dimensions

### Step 6: Adjust Image Display

1. Use the **Brightness slider** to make the image lighter or darker
2. Use the **Contrast slider** to increase or decrease contrast
3. **Click the refresh icon** to reset to default values
4. **Toggle visibility** icon to show/hide annotations

## 💡 Tips & Tricks

### For Best Results
- **Upload high-quality images** for better visualization
- **Use descriptive annotations** to build a comprehensive case study
- **Review metadata** to understand image acquisition parameters
- **Experiment with brightness/contrast** to highlight different features

### Keyboard Shortcuts
- **Esc:** Close viewer and return to home screen
- **Refresh browser:** Reload the application

### Browser Compatibility
- ✅ **Chrome/Edge:** Recommended for best performance
- ✅ **Firefox:** Fully supported
- ✅ **Safari:** Supported with minor limitations
- ⚠️ **Mobile browsers:** Functional but desktop experience recommended

## 🔍 Understanding the Interface

### Home Screen Components

**Upload Card (Top)**
- Large blue card with cloud upload icon
- Primary action button for file selection
- Instructions and app description

**Image Gallery (Below)**
- Responsive grid layout
- Thumbnail previews of uploaded images
- Metadata display on each card:
  - File name
  - Modality type
  - Upload timestamp
  - Number of findings (if any)
- Delete button (trash icon) on each card

### Viewer Screen Components

**Top Bar**
- Back arrow to return to home
- Image title
- Visibility toggle for annotations
- Info button for metadata

**Image Controls Panel**
- Brightness slider (0.5x to 2.0x)
- Contrast slider (0.5x to 2.0x)
- Reset button to restore defaults

**Main Display Area**
- Black background for optimal viewing
- Centered image with original aspect ratio
- Smooth zoom and pan capabilities

**Pathology Panel (Right Sidebar)**
- "Pathology Detection" header
- "Detect" button for AI analysis
- List of detected/annotated findings
- Each finding shows:
  - Icon with color-coded severity
  - Finding type and description
  - Confidence percentage (for AI detections)
  - Delete button
- "Add Manual Annotation" button at bottom

## 🎯 Common Use Cases

### Case Study Review
1. Upload a case image
2. Run pathology detection
3. Review and validate findings
4. Add your own observations
5. Save for later reference

### Teaching Preparation
1. Upload educational cases
2. Annotate key findings
3. Note severity and importance
4. Share URL with students
5. Discuss in class or online

### Self-Study
1. Upload practice cases
2. Attempt diagnosis first
3. Use detection for hints
4. Compare with textbook findings
5. Build personal case library

### Collaborative Learning
1. Share application URL with peers
2. Upload interesting cases
3. Discuss findings together
4. Learn from each other's annotations
5. Build group knowledge base

## 🐛 Troubleshooting

### Upload Issues
**Problem:** File won't upload
- **Check:** File format is supported (.dcm, .png, .jpg)
- **Check:** File size is reasonable (< 50MB)
- **Try:** Refresh browser and try again

### Display Issues
**Problem:** Image appears too dark/bright
- **Solution:** Use brightness/contrast sliders
- **Try:** Click reset button to restore defaults

### Detection Issues
**Problem:** No pathologies detected
- **Note:** This is a demonstration system
- **Tip:** Use manual annotation feature
- **Remember:** Not all images have findings

### Performance Issues
**Problem:** Application runs slowly
- **Check:** Browser is up to date
- **Try:** Close unnecessary browser tabs
- **Recommendation:** Use Chrome or Edge for best performance

## 📚 Sample Workflow

### Complete Analysis Session

```
1. UPLOAD
   └─> Select DICOM file from computer
   └─> Wait for upload confirmation
   └─> See thumbnail in gallery

2. OPEN VIEWER
   └─> Click on uploaded image card
   └─> Viewer opens with full image

3. ADJUST DISPLAY
   └─> Increase brightness if needed
   └─> Adjust contrast for detail
   └─> Zoom/pan to region of interest

4. DETECT FINDINGS
   └─> Click "Detect" button
   └─> Review automated detections
   └─> Check confidence scores

5. ADD ANNOTATIONS
   └─> Click "Add Manual Annotation"
   └─> Describe your observations
   └─> Set appropriate severity
   └─> Save annotation

6. REVIEW METADATA
   └─> Click info icon
   └─> Review patient/study data
   └─> Check technical parameters
   └─> Note storage URL

7. FINALIZE
   └─> Review all findings
   └─> Adjust any annotations
   └─> Return to home screen
   └─> Upload next case
```

## 🌐 GCP Storage Information

### Your Bucket Details
- **Bucket Name:** `radcert-dicom-uploads`
- **Storage URL:** https://storage.googleapis.com/radcert-dicom-uploads/
- **Region:** US
- **Access:** Public read (for demo purposes)

### Uploaded Files
All uploaded files are automatically stored in the GCP bucket with:
- Unique timestamp-based filenames
- Public URLs for easy access
- Permanent storage (until manually deleted)

## 📞 Need Help?

### Common Questions

**Q: Can I download my uploaded images?**
A: Yes, use the storage URL provided in the metadata dialog.

**Q: Are my uploads private?**
A: No, this is a demo system with public storage. Do not upload sensitive/real patient data.

**Q: Can I share images with others?**
A: Yes, share the application URL - all uploaded images are visible to all users.

**Q: How long are images stored?**
A: Images remain stored indefinitely in the GCP bucket.

**Q: Can I use this for real medical diagnosis?**
A: No, this is an educational tool only. Not for clinical use.

### Technical Support

For technical issues or questions:
1. Check this guide's troubleshooting section
2. Review PROJECT_INFO.md for detailed documentation
3. Contact your instructor or system administrator

---

**Happy Learning! 📚🏥**

Start exploring medical imaging with RadCert DICOM Viewer today!

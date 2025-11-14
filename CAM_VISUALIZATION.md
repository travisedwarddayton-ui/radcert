# Class Activation Maps (CAM) Integration

## Overview

The Ensemble + CAM system now provides **visual explainability** through Class Activation Maps (CAM), showing WHERE in the chest X-ray the AI is looking for each pathology.

## What are Class Activation Maps?

Class Activation Maps (CAM) are gradient-weighted heatmaps that highlight the regions of an image that were most important for the AI's prediction. They answer the question: "Which parts of the chest X-ray contributed to detecting this pathology?"

### Visual Interpretation

- 🔴 **Red/Yellow regions**: High attention - AI focuses here
- 🟠 **Orange regions**: Moderate attention  
- 🟢 **Green regions**: Low attention
- 🔵 **Blue regions**: Minimal attention

## How It Works

### 1. Gradient-Weighted Backpropagation

```python
# Register hook to capture gradients
def backward_hook(module, grad_input, grad_output):
    gradients_list.append(grad_output[0])

hook = model.features.register_full_backward_hook(backward_hook)

# Forward pass
outputs, features = model(input_tensor)

# Backward pass for each class
class_score = outputs[0, class_idx]
class_score.backward(retain_graph=True)

# Get gradients from hook
gradients = gradients_list[0]
```

### 2. Global Average Pooling

```python
# Weight each feature map by its importance
weights = torch.mean(gradients, dim=(2, 3), keepdim=True)
```

### 3. Weighted Feature Combination

```python
# Combine weighted features
cam = torch.sum(weights * features, dim=1, keepdim=True)
cam = F.relu(cam)  # Only positive contributions
```

### 4. Normalization & Visualization

```python
# Normalize to 0-1 range
cam = (cam - cam.min()) / (cam.max() - cam.min())

# Resize to original image size
cam_resized = cv2.resize(cam, (orig_width, orig_height))

# Apply colormap
heatmap = cv2.applyColorMap(np.uint8(255 * cam_resized), cv2.COLORMAP_JET)

# Overlay on original (50% transparency)
overlay = 0.5 * original + 0.5 * heatmap
```

## Service Architecture

### Ensemble + CAM Detection Service (Port 8082)

**Components:**
1. **CheXNet with CAM support** - DenseNet121 modified to return features
2. **Computer Vision** - Traditional detection for validation
3. **CAM Generator** - Creates heatmaps for each pathology
4. **Ensemble Logic** - Combines predictions with confidence ranking

**Endpoint:** `POST http://localhost:8082/`

**Request:**
- Headers: `Content-Type: application/octet-stream`
- Body: PNG/DICOM chest X-ray image bytes

**Response:**
```json
{
  "findings": [
    {
      "id": "atelectasis_0",
      "type": "Atelectasis",
      "confidence": 0.704,
      "chexnet_prob": 0.704,
      "cv_support": false,
      "source": "DeepLearning",
      "class_index": 0,
      "description": "Atelectasis detected with 70.4% probability."
    }
  ],
  "annotated_image": "<base64_encoded_png>",
  "total_findings": 12,
  "model": "Ensemble + CAM (CheXNet + CV)",
  "cam_available": true,
  "chexnet_scores": {
    "Atelectasis": 0.704,
    "Cardiomegaly": 0.423,
    ...
  }
}
```

## Annotated Image Layout

```
┌─────────────────────────────────────────────────────────────┐
│ 🔀 Ensemble + CAM: Class Activation Maps Show WHERE AI Detects │
├──────────────────────┬──────────────────────────────────────┤
│                      │ 🎨 Top 5 Findings - Heatmaps         │
│   Original           │                                       │
│   Chest X-ray        │  ┌───────────┐  ┌───────────┐       │
│                      │  │ Atelectasis│  │   Mass    │       │
│   (512x512 or        │  │   70.4%   │  │   64.9%   │       │
│    original size)    │  └───────────┘  └───────────┘       │
│                      │                                       │
│                      │  ┌───────────┐  ┌───────────┐       │
│                      │  │ Emphysema │  │Consolidat.│       │
│                      │  │   57.9%   │  │   57.2%   │       │
│                      │  └───────────┘  └───────────┘       │
│                      │                                       │
│                      │  ┌───────────┐                       │
│                      │  │ Effusion  │                       │
│                      │  │   54.2%   │                       │
│                      │  └───────────┘                       │
└──────────────────────┴──────────────────────────────────────┘
│ 🔴 Red/Yellow = High attention | 🔵 Blue = Low attention    │
│ Total findings: 12 | Showing top 5 with CAM visualization   │
└─────────────────────────────────────────────────────────────┘
```

## Clinical Benefits

### 1. **Explainability**
- Clinicians can see WHERE the AI is looking
- Validates AI decisions with visual evidence
- Builds trust in AI predictions

### 2. **Education**
- Shows characteristic patterns of each pathology
- Helps train radiologists and students
- Visual learning tool

### 3. **Quality Assurance**
- Detect if AI is looking at wrong regions (artifacts, borders)
- Identify potential false positives
- Validate detection quality

### 4. **Differential Diagnosis**
- Multiple pathologies can be visualized simultaneously
- Compare attention patterns across findings
- Understand overlapping conditions

## Example Use Cases

### Case 1: Pneumonia Detection

**Scenario:** CheXNet detects Pneumonia at 75% confidence

**CAM Heatmap Shows:**
- 🔴 High attention in right lower lung field
- 🟠 Moderate attention in right middle lobe
- 🔵 Low attention in left lung (normal)

**Interpretation:** AI correctly focuses on consolidation region typical of pneumonia

### Case 2: Cardiomegaly Assessment

**Scenario:** CheXNet detects Cardiomegaly at 68% confidence

**CAM Heatmap Shows:**
- 🔴 High attention on cardiac silhouette borders
- 🔴 Attention at CT ratio measurement points
- 🔵 Low attention in lung fields

**Interpretation:** AI correctly assesses heart size boundaries

### Case 3: Artifact Detection

**Scenario:** CheXNet detects Mass at 45% confidence

**CAM Heatmap Shows:**
- 🔴 High attention on patient label area (top left corner)
- 🔵 Low attention in actual lung fields

**Interpretation:** False positive - AI confused label/artifact for pathology

## Flutter Integration

### Detection Function

```dart
Future<void> _detectPathologies(BuildContext context, DicomImage image) async {
  // Call Ensemble + CAM service
  final response = await http.post(
    Uri.parse('https://8082-...sandbox.novita.ai'),
    headers: {'Content-Type': 'application/octet-stream'},
    body: image.imageBytes,
  ).timeout(const Duration(seconds: 30));

  if (response.statusCode == 200) {
    final responseData = json.decode(response.body);
    
    // Get CAM annotated image
    if (responseData.containsKey('annotated_image')) {
      final annotatedBase64 = responseData['annotated_image'] as String;
      setState(() {
        _annotatedImageBytes = base64.decode(annotatedBase64);
      });
    }
    
    // Process findings
    final findings = responseData['findings'] as List;
    for (final finding in findings) {
      // Add to UI with confidence and source
    }
  }
}
```

### Display CAM Overlay

```dart
// Show original or CAM annotated view
child: _annotatedImageBytes != null && _showAnnotations
  ? Image.memory(_annotatedImageBytes!)  // CAM heatmaps
  : Image.memory(image.imageBytes),     // Original
```

## Technical Details

### Model Architecture

**CheXNet Model:**
- Base: DenseNet121 (121 layers)
- Features: 1024 channels at 7x7 resolution (after avgpool from 14x14)
- Classifier: Linear(1024 → 14) + Sigmoid
- Output: 14 pathology probabilities

**CAM Resolution:**
- Feature maps: 7x7 (from DenseNet121 features before avgpool)
- Upsampled to: Original image size (e.g., 512x512)
- Interpolation: Bilinear

### Gradient Hook Implementation

```python
class CheXNetModel(nn.Module):
    def __init__(self, num_classes=14):
        super().__init__()
        self.features = models.densenet121().features
        self.classifier = nn.Sequential(
            nn.Linear(1024, num_classes),
            nn.Sigmoid()
        )
        self.avgpool = nn.AdaptiveAvgPool2d((1, 1))
    
    def forward(self, x):
        features = self.features(x)  # [B, 1024, 7, 7]
        pooled = self.avgpool(features)  # [B, 1024, 1, 1]
        pooled = torch.flatten(pooled, 1)  # [B, 1024]
        output = self.classifier(pooled)  # [B, 14]
        return output, features
```

### Gradient Capture

```python
gradients_list = []

def backward_hook(module, grad_input, grad_output):
    gradients_list.append(grad_output[0])

hook = model.features.register_full_backward_hook(backward_hook)

# Forward + backward for each class
for class_idx in range(14):
    gradients_list.clear()
    model.zero_grad()
    
    class_score = outputs[0, class_idx]
    class_score.backward(retain_graph=True)
    
    gradients = gradients_list[0]  # [B, 1024, 7, 7]
    weights = torch.mean(gradients, dim=(2, 3))  # [B, 1024]
    cam = torch.sum(weights * features, dim=1)  # [B, 7, 7]

hook.remove()
```

## Limitations

### 1. **ImageNet Weights**
- Currently using ImageNet pre-trained DenseNet121
- Not fine-tuned on chest X-rays specifically
- Real CheXNet uses ChestX-ray14 trained weights

### 2. **CAM Resolution**
- 7x7 feature maps → coarse localization
- May miss small nodules or subtle findings
- Higher resolution models (Grad-CAM++) could improve

### 3. **Computational Cost**
- Generates 14 CAMs per image (one per class)
- Requires gradient computation for each class
- ~4-5 seconds per image on CPU

### 4. **Multi-pathology Overlap**
- Some CAMs may show similar regions
- Doesn't distinguish overlapping conditions well
- Requires clinical correlation

## Future Improvements

1. **Fine-tuned Weights**: Train on ChestX-ray14 or MIMIC-CXR dataset
2. **Higher Resolution CAMs**: Use Grad-CAM++ or Score-CAM
3. **Bounding Boxes**: Convert CAM regions to bounding boxes
4. **Ensemble CAMs**: Combine multiple model CAMs for consensus
5. **Temporal Comparison**: Show CAM evolution across patient timeline

## References

1. **Grad-CAM**: Selvaraju et al., "Grad-CAM: Visual Explanations from Deep Networks" (ICCV 2017)
2. **CheXNet**: Rajpurkar et al., "CheXNet: Radiologist-Level Pneumonia Detection" (2017)
3. **DenseNet**: Huang et al., "Densely Connected Convolutional Networks" (CVPR 2017)

## Summary

The CAM integration provides **visual explainability** that transforms the AI from a "black box" into an interpretable tool. Clinicians can now:

- ✅ See WHERE the AI is looking
- ✅ Validate AI decisions visually
- ✅ Detect false positives from artifacts
- ✅ Build trust through transparency
- ✅ Learn characteristic pathology patterns

This is a critical step toward **responsible AI in medical imaging**.

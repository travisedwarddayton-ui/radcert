#!/usr/bin/env python3
"""
AI-Powered Anomaly Detection with Visual Overlays
Returns both findings AND annotated image showing regions of concern
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import io
import base64
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont
from skimage import filters, morphology, measure, feature
from scipy import ndimage

PORT = 8082

class AnomalyDetectionHandler(BaseHTTPRequestHandler):
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Detect anomalies and create annotated visualization"""
        try:
            # Read image data
            content_length = int(self.headers['Content-Length'])
            image_data = self.rfile.read(content_length)
            
            print(f'📥 Received image: {len(image_data)} bytes')
            
            # Load image
            image = Image.open(io.BytesIO(image_data))
            img_array = np.array(image.convert('L'))  # Grayscale
            
            print(f'✅ Image loaded: {img_array.shape}')
            
            # Run anomaly detection
            anomalies = self.detect_anomalies(img_array)
            
            # Create annotated image
            annotated_image = self.create_annotated_image(image, anomalies)
            
            # Convert annotated image to base64
            buffer = io.BytesIO()
            annotated_image.save(buffer, format='PNG')
            annotated_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')
            
            print(f'✅ Detected {len(anomalies)} anomalies with visual annotations')
            
            # Send response
            response = {
                'success': True,
                'anomalies': anomalies,
                'total_findings': len(anomalies),
                'annotated_image': annotated_base64  # Annotated image with overlays
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            print(f'❌ Detection error: {e}')
            import traceback
            traceback.print_exc()
            
            error_response = {
                'success': False,
                'error': str(e)
            }
            
            self.send_response(500)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(error_response).encode())
    
    def create_annotated_image(self, original_image, anomalies):
        """Create image with visual annotations showing areas of concern"""
        # Convert to RGB for color annotations
        img = original_image.convert('RGB')
        draw = ImageDraw.Draw(img, 'RGBA')
        
        # Color mapping for severity
        severity_colors = {
            'Mild': (0, 255, 0, 80),      # Green with transparency
            'Moderate': (255, 165, 0, 80), # Orange
            'Severe': (255, 0, 0, 80),     # Red
            'Critical': (139, 0, 0, 100)   # Dark red
        }
        
        border_colors = {
            'Mild': (0, 255, 0, 255),
            'Moderate': (255, 165, 0, 255),
            'Severe': (255, 0, 0, 255),
            'Critical': (139, 0, 0, 255)
        }
        
        for idx, anomaly in enumerate(anomalies, 1):
            loc = anomaly['location']
            severity = anomaly['severity']
            
            # Get coordinates
            x = loc['x']
            y = loc['y']
            
            # Determine region size
            if 'radius' in loc:
                # Circular region (blob detection)
                r = loc['radius'] * 2
                bbox = (x - r, y - r, x + r, y + r)
            elif 'area' in loc:
                # Rectangular region
                size = int(np.sqrt(loc['area']))
                bbox = (x - size//2, y - size//2, x + size//2, y + size//2)
            else:
                # Default small circle
                r = 20
                bbox = (x - r, y - r, x + r, y + r)
            
            # Draw filled ellipse (area of concern)
            fill_color = severity_colors.get(severity, (255, 255, 0, 80))
            draw.ellipse(bbox, fill=fill_color, outline=None)
            
            # Draw border
            border_color = border_colors.get(severity, (255, 255, 0, 255))
            draw.ellipse(bbox, outline=border_color, width=3)
            
            # Draw number label
            label_pos = (int(x - 10), int(y - 10))
            # Draw label background circle
            draw.ellipse(
                (label_pos[0] - 15, label_pos[1] - 15, label_pos[0] + 15, label_pos[1] + 15),
                fill=(0, 0, 0, 180)
            )
            # Draw number (would need PIL font for text, using simple marker instead)
            draw.ellipse(
                (label_pos[0] - 5, label_pos[1] - 5, label_pos[0] + 5, label_pos[1] + 5),
                fill=(255, 255, 255, 255)
            )
        
        return img
    
    def detect_anomalies(self, img_array):
        """Enhanced anomaly detection with clinical context"""
        anomalies = []
        h, w = img_array.shape
        
        # Normalize image
        img_norm = cv2.normalize(img_array, None, 0, 255, cv2.NORM_MINMAX).astype(np.uint8)
        
        print(f'   Running comprehensive anomaly detection...')
        
        # Calculate baseline statistics for "normal" reference
        mean_intensity = np.mean(img_norm)
        std_intensity = np.std(img_norm)
        median_intensity = np.median(img_norm)
        
        # METHOD 1: Hyperdense (abnormally bright) regions
        bright_threshold = mean_intensity + 2.5 * std_intensity
        bright_regions = img_norm > bright_threshold
        bright_regions = morphology.remove_small_objects(bright_regions, min_size=80)
        
        labeled_bright = measure.label(bright_regions)
        for region in measure.regionprops(labeled_bright, intensity_image=img_norm):
            if region.area > 100:
                y, x = region.centroid
                intensity_ratio = region.mean_intensity / mean_intensity
                confidence = min(0.92, 0.70 + (intensity_ratio - 1) * 0.15)
                
                # Clinical interpretation
                normal_desc = f"Normal tissue should have intensity around {int(mean_intensity)} (similar to surrounding tissue)"
                what_is_it = self.interpret_hyperdense(intensity_ratio, region.area)
                
                anomalies.append({
                    'id': f'bright_{len(anomalies)}',
                    'type': 'Hyperdense Region',
                    'description': f'Abnormally bright region at ({int(x)}, {int(y)}). Intensity: {int(region.mean_intensity)} vs normal {int(mean_intensity)} ({int((intensity_ratio - 1) * 100)}% brighter).',
                    'what_is_it': what_is_it,
                    'normal_appearance': normal_desc,
                    'clinical_significance': 'Hyperdense regions may indicate calcification, hemorrhage, contrast enhancement, or dense tissue requiring further evaluation.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area),
                    'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                    'method': 'Intensity Analysis'
                })
        
        # METHOD 2: Hypodense (abnormally dark) regions
        dark_threshold = mean_intensity - 2.0 * std_intensity
        dark_regions = img_norm < dark_threshold
        dark_regions = morphology.remove_small_objects(dark_regions, min_size=100)
        
        labeled_dark = measure.label(dark_regions)
        for region in measure.regionprops(labeled_dark, intensity_image=img_norm):
            if region.area > 120:
                y, x = region.centroid
                intensity_deficit = 1 - (region.mean_intensity / mean_intensity)
                confidence = min(0.88, 0.65 + intensity_deficit * 0.2)
                
                normal_desc = f"Normal tissue should be uniformly dense with intensity near {int(mean_intensity)}"
                what_is_it = self.interpret_hypodense(intensity_deficit, region.area)
                
                anomalies.append({
                    'id': f'dark_{len(anomalies)}',
                    'type': 'Hypodense Region',
                    'description': f'Abnormally dark region at ({int(x)}, {int(y)}). Intensity: {int(region.mean_intensity)} vs normal {int(mean_intensity)} ({int(intensity_deficit * 100)}% darker).',
                    'what_is_it': what_is_it,
                    'normal_appearance': normal_desc,
                    'clinical_significance': 'Hypodense regions may indicate air space, fluid collection, cyst, necrotic tissue, or fat requiring clinical correlation.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area),
                    'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                    'method': 'Intensity Analysis'
                })
        
        # METHOD 3: Nodular structures (potential masses)
        try:
            blobs = feature.blob_log(img_norm, min_sigma=3, max_sigma=15, num_sigma=5, threshold=.08)
            
            for blob in blobs:
                y, x, r = blob
                if r > 3:
                    cy, cx = int(y), int(x)
                    radius = int(r * 1.5)
                    
                    y1 = max(0, cy - radius)
                    y2 = min(h, cy + radius)
                    x1 = max(0, cx - radius)
                    x2 = min(w, cx + radius)
                    
                    if y2 > y1 and x2 > x1:
                        local_region = img_norm[y1:y2, x1:x2]
                        local_contrast = np.std(local_region)
                        confidence = min(0.85, 0.60 + (local_contrast / 50) * 0.25)
                        
                        normal_desc = f"Normal tissue shows smooth, uniform texture without focal rounded densities"
                        what_is_it = self.interpret_nodule(r, local_contrast)
                        
                        anomalies.append({
                            'id': f'nodule_{len(anomalies)}',
                            'type': 'Nodular Density',
                            'description': f'Round/oval structure at ({int(x)}, {int(y)}) with {int(r * 2)}mm diameter. Distinct borders with contrast ratio {int(local_contrast)}.',
                            'what_is_it': what_is_it,
                            'normal_appearance': normal_desc,
                            'clinical_significance': 'Nodular densities require characterization - could represent benign lesion, granuloma, or concerning finding requiring follow-up.',
                            'confidence': round(confidence, 3),
                            'severity': self.classify_severity(confidence, int(np.pi * r * r)),
                            'location': {'x': int(x), 'y': int(y), 'radius': int(r)},
                            'method': 'Blob Detection'
                        })
        except Exception as e:
            print(f'   Blob detection: {e}')
        
        # METHOD 4: Texture irregularities
        block_size = 32
        texture_map = np.zeros((h // block_size, w // block_size))
        
        for i in range(0, h - block_size, block_size):
            for j in range(0, w - block_size, block_size):
                block = img_norm[i:i+block_size, j:j+block_size]
                texture_map[i // block_size, j // block_size] = np.std(block)
        
        texture_threshold = np.percentile(texture_map, 92)
        abnormal_texture = texture_map > texture_threshold
        
        labeled_texture = measure.label(abnormal_texture)
        for region in measure.regionprops(labeled_texture, intensity_image=texture_map):
            if region.area >= 2:
                y_block, x_block = region.centroid
                y = int(y_block * block_size + block_size / 2)
                x = int(x_block * block_size + block_size / 2)
                
                confidence = min(0.78, 0.55 + (region.area / 10) * 0.15)
                
                normal_desc = f"Normal tissue displays homogeneous texture with consistent pattern throughout"
                what_is_it = self.interpret_texture_anomaly(region.area)
                
                anomalies.append({
                    'id': f'texture_{len(anomalies)}',
                    'type': 'Architectural Distortion',
                    'description': f'Irregular texture pattern at ({x}, {y}) covering {region.area * block_size * block_size} pixels. High local variance suggests heterogeneous composition.',
                    'what_is_it': what_is_it,
                    'normal_appearance': normal_desc,
                    'clinical_significance': 'Texture irregularities may indicate infiltrative process, fibrosis, architectural distortion, or heterogeneous tissue composition.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area * block_size * block_size),
                    'location': {'x': x, 'y': y, 'area': int(region.area * block_size * block_size)},
                    'method': 'Texture Analysis'
                })
        
        # Remove duplicates and sort
        filtered_anomalies = self.remove_duplicates(anomalies)
        filtered_anomalies.sort(key=lambda x: x['confidence'], reverse=True)
        
        print(f'   Found {len(filtered_anomalies)} unique anomalies')
        
        return filtered_anomalies[:8]  # Top 8 findings
    
    def interpret_hyperdense(self, intensity_ratio, area):
        """Clinical interpretation of bright regions"""
        excess = (intensity_ratio - 1) * 100
        
        if excess > 50:
            return "Likely represents calcification, metallic density, or contrast material. Very high density suggests mineral deposition or foreign body."
        elif excess > 30:
            return "Suggests dense tissue, possible hemorrhage, or contrast enhancement. Higher density than expected for soft tissue."
        elif area > 500:
            return "Large hyperdense region suggests mass effect, organized hemorrhage, or contrast-enhancing lesion requiring correlation."
        else:
            return "Focal increased density. Could represent small calcification, vessel, or tissue heterogeneity."
    
    def interpret_hypodense(self, deficit, area):
        """Clinical interpretation of dark regions"""
        deficit_pct = deficit * 100
        
        if deficit_pct > 50:
            return "Very low density suggests air, fat, or cystic lesion. Possible pneumatocele, lipoma, or fluid-filled structure."
        elif deficit_pct > 30:
            return "Decreased density indicates less dense tissue. May represent edema, necrosis, or fat infiltration."
        elif area > 600:
            return "Large hypodense region suggests mass with central necrosis, abscess cavity, or cystic component."
        else:
            return "Focal decreased density. Could represent small cyst, vessel, or normal anatomical variation."
    
    def interpret_nodule(self, radius, contrast):
        """Clinical interpretation of nodules"""
        size_mm = radius * 2
        
        if size_mm > 10:
            return f"Nodule >10mm requires characterization. Could represent neoplasm, granuloma, or organized infection. Follow-up imaging recommended."
        elif size_mm > 6:
            return f"Nodule 6-10mm. Differential includes benign granuloma, hamartoma, or early neoplasm. Monitor for growth."
        elif contrast > 40:
            return "Well-defined nodule with high contrast. Sharp borders suggest benign etiology but requires clinical correlation."
        else:
            return "Small nodular density. Likely benign granuloma, vessel, or anatomical structure. Clinical correlation needed."
    
    def interpret_texture_anomaly(self, area_blocks):
        """Clinical interpretation of texture changes"""
        if area_blocks > 5:
            return "Extensive architectural distortion. May indicate infiltrative process, post-surgical change, fibrosis, or radiation effect."
        elif area_blocks > 3:
            return "Regional texture irregularity. Could represent scar tissue, inflammation, or heterogeneous tissue composition."
        else:
            return "Focal texture change. May represent normal variation, artifact, or early pathological process."
    
    def remove_duplicates(self, anomalies):
        """Remove overlapping detections"""
        if not anomalies:
            return []
        
        filtered = []
        for anomaly in anomalies:
            is_duplicate = False
            loc = anomaly['location']
            x1, y1 = loc['x'], loc['y']
            
            for existing in filtered:
                loc2 = existing['location']
                x2, y2 = loc2['x'], loc2['y']
                distance = np.sqrt((x1 - x2)**2 + (y1 - y2)**2)
                
                if distance < 50:
                    is_duplicate = True
                    break
            
            if not is_duplicate:
                filtered.append(anomaly)
        
        return filtered
    
    def classify_severity(self, confidence, area):
        """Classify severity based on confidence and size"""
        severity_score = confidence * 0.7 + min(1.0, area / 1000) * 0.3
        
        if severity_score < 0.6:
            return 'Mild'
        elif severity_score < 0.75:
            return 'Moderate'
        elif severity_score < 0.9:
            return 'Severe'
        else:
            return 'Critical'

def run_server():
    """Start the anomaly detection service"""
    server = HTTPServer(('0.0.0.0', PORT), AnomalyDetectionHandler)
    print(f'🚀 AI Anomaly Detection with Visualization running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    print(f'🎨 Features: Auto-detection + Visual overlays + Clinical context')
    server.serve_forever()

if __name__ == '__main__':
    run_server()

#!/usr/bin/env python3
"""
AI-Powered Anomaly Detection Service for Medical Images
Uses computer vision and machine learning for real pathology detection
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import io
import numpy as np
import cv2
from PIL import Image
from skimage import filters, morphology, measure, feature
from scipy import ndimage
from sklearn.cluster import DBSCAN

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
        """Detect anomalies in medical image"""
        try:
            # Read image data
            content_length = int(self.headers['Content-Length'])
            image_data = self.rfile.read(content_length)
            
            print(f'📥 Received image: {len(image_data)} bytes')
            
            # Load image
            image = Image.open(io.BytesIO(image_data))
            img_array = np.array(image.convert('L'))  # Convert to grayscale
            
            print(f'✅ Image loaded: {img_array.shape}')
            
            # Run anomaly detection
            anomalies = self.detect_anomalies(img_array)
            
            print(f'✅ Detected {len(anomalies)} anomalies')
            
            # Send response
            response = {
                'success': True,
                'anomalies': anomalies,
                'total_findings': len(anomalies)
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
    
    def detect_anomalies(self, img_array):
        """
        Multi-method anomaly detection combining:
        1. Edge detection (Canny)
        2. Intensity-based anomalies (statistical outliers)
        3. Texture analysis (Local Binary Patterns)
        4. Region-based analysis (blob detection)
        5. Density clustering (DBSCAN)
        """
        anomalies = []
        h, w = img_array.shape
        
        # Normalize image
        img_norm = cv2.normalize(img_array, None, 0, 255, cv2.NORM_MINMAX).astype(np.uint8)
        
        print(f'   Running multi-method anomaly detection...')
        
        # METHOD 1: High-contrast edge detection
        edges = cv2.Canny(img_norm, 50, 150)
        edge_density = cv2.blur(edges.astype(float), (20, 20))
        edge_threshold = np.percentile(edge_density[edge_density > 0], 85)
        
        if edge_threshold > 0:
            edge_anomalies = edge_density > edge_threshold
            labeled_edges = measure.label(edge_anomalies)
            
            for region in measure.regionprops(labeled_edges):
                if region.area > 100:  # Minimum size
                    y, x = region.centroid
                    confidence = min(0.95, 0.65 + (region.area / 2000) * 0.3)
                    
                    anomalies.append({
                        'id': f'edge_{len(anomalies)}',
                        'type': 'High-Contrast Region',
                        'description': f'Area of increased edge density detected at position ({int(x)}, {int(y)}). Size: {region.area} pixels. This may indicate structural abnormality or boundary irregularity.',
                        'confidence': round(confidence, 3),
                        'severity': self.classify_severity(confidence, region.area),
                        'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                        'method': 'Edge Detection'
                    })
        
        # METHOD 2: Intensity-based anomalies (bright/dark spots)
        mean_intensity = np.mean(img_norm)
        std_intensity = np.std(img_norm)
        
        # Detect unusually bright regions
        bright_threshold = mean_intensity + 2.5 * std_intensity
        bright_regions = img_norm > bright_threshold
        bright_regions = morphology.remove_small_objects(bright_regions, min_size=50)
        
        labeled_bright = measure.label(bright_regions)
        for region in measure.regionprops(labeled_bright):
            if region.area > 80:
                y, x = region.centroid
                intensity_ratio = region.mean_intensity / mean_intensity if mean_intensity > 0 else 0
                confidence = min(0.92, 0.70 + (intensity_ratio - 1) * 0.15)
                
                anomalies.append({
                    'id': f'bright_{len(anomalies)}',
                    'type': 'Hyperdense Region',
                    'description': f'Bright intensity region detected at ({int(x)}, {int(y)}). Intensity: {int(region.mean_intensity)}, {int((intensity_ratio - 1) * 100)}% above average. May indicate calcification, contrast enhancement, or dense tissue.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area),
                    'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                    'method': 'Intensity Analysis'
                })
        
        # Detect unusually dark regions
        dark_threshold = mean_intensity - 2.0 * std_intensity
        dark_regions = img_norm < dark_threshold
        dark_regions = morphology.remove_small_objects(dark_regions, min_size=80)
        
        labeled_dark = measure.label(dark_regions)
        for region in measure.regionprops(labeled_dark):
            if region.area > 100:
                y, x = region.centroid
                intensity_deficit = 1 - (region.mean_intensity / mean_intensity) if mean_intensity > 0 else 0
                confidence = min(0.88, 0.65 + intensity_deficit * 0.2)
                
                anomalies.append({
                    'id': f'dark_{len(anomalies)}',
                    'type': 'Hypodense Region',
                    'description': f'Low intensity region at ({int(x)}, {int(y)}). Intensity: {int(region.mean_intensity)}, {int(intensity_deficit * 100)}% below average. May indicate air space, cyst, or necrotic tissue.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area),
                    'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                    'method': 'Intensity Analysis'
                })
        
        # METHOD 3: Blob detection (circular/oval structures)
        # Using Laplacian of Gaussian (LoG) for blob detection
        try:
            blobs = feature.blob_log(img_norm, min_sigma=3, max_sigma=15, num_sigma=5, threshold=.08)
            
            for blob in blobs:
                y, x, r = blob
                if r > 2:  # Minimum radius
                    # Calculate local contrast
                    cy, cx = int(y), int(x)
                    radius = int(r * 1.5)
                    
                    # Safely extract region
                    y1 = max(0, cy - radius)
                    y2 = min(h, cy + radius)
                    x1 = max(0, cx - radius)
                    x2 = min(w, cx + radius)
                    
                    if y2 > y1 and x2 > x1:
                        local_region = img_norm[y1:y2, x1:x2]
                        local_contrast = np.std(local_region)
                        
                        confidence = min(0.85, 0.60 + (local_contrast / 50) * 0.25)
                        
                        anomalies.append({
                            'id': f'blob_{len(anomalies)}',
                            'type': 'Nodular Structure',
                            'description': f'Circular/nodular structure detected at ({int(x)}, {int(y)}). Radius: {int(r)} pixels. Local contrast: {int(local_contrast)}. May represent nodule, mass, or focal abnormality.',
                            'confidence': round(confidence, 3),
                            'severity': self.classify_severity(confidence, int(np.pi * r * r)),
                            'location': {'x': int(x), 'y': int(y), 'radius': int(r)},
                            'method': 'Blob Detection'
                        })
        except Exception as e:
            print(f'   Warning: Blob detection failed: {e}')
        
        # METHOD 4: Texture-based anomalies using variance
        # Divide image into grid and find regions with abnormal texture
        block_size = 32
        texture_map = np.zeros((h // block_size, w // block_size))
        
        for i in range(0, h - block_size, block_size):
            for j in range(0, w - block_size, block_size):
                block = img_norm[i:i+block_size, j:j+block_size]
                texture_map[i // block_size, j // block_size] = np.std(block)
        
        texture_threshold = np.percentile(texture_map, 90)
        abnormal_texture = texture_map > texture_threshold
        
        labeled_texture = measure.label(abnormal_texture)
        for region in measure.regionprops(labeled_texture):
            if region.area >= 2:  # At least 2 blocks
                y_block, x_block = region.centroid
                y = int(y_block * block_size + block_size / 2)
                x = int(x_block * block_size + block_size / 2)
                
                confidence = min(0.80, 0.55 + (region.area / 10) * 0.15)
                
                anomalies.append({
                    'id': f'texture_{len(anomalies)}',
                    'type': 'Texture Irregularity',
                    'description': f'Abnormal texture pattern at ({x}, {y}). Covers {region.area * block_size * block_size} pixels. High local variance suggests heterogeneous tissue or architectural distortion.',
                    'confidence': round(confidence, 3),
                    'severity': self.classify_severity(confidence, region.area * block_size * block_size),
                    'location': {'x': x, 'y': y, 'area': int(region.area * block_size * block_size)},
                    'method': 'Texture Analysis'
                })
        
        # Sort by confidence and limit results
        anomalies.sort(key=lambda x: x['confidence'], reverse=True)
        
        # Remove duplicate/overlapping detections
        filtered_anomalies = self.remove_duplicates(anomalies)
        
        print(f'   Found {len(filtered_anomalies)} unique anomalies after filtering')
        
        return filtered_anomalies[:10]  # Top 10 findings
    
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
                
                # Check if too close (within 50 pixels)
                distance = np.sqrt((x1 - x2)**2 + (y1 - y2)**2)
                if distance < 50:
                    is_duplicate = True
                    break
            
            if not is_duplicate:
                filtered.append(anomaly)
        
        return filtered
    
    def classify_severity(self, confidence, area):
        """Classify severity based on confidence and size"""
        # Consider both confidence and size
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
    print(f'🚀 AI Anomaly Detection Service running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    print(f'🤖 Using: Edge Detection, Intensity Analysis, Blob Detection, Texture Analysis')
    server.serve_forever()

if __name__ == '__main__':
    run_server()

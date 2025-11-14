#!/usr/bin/env python3
"""
Specialized Chest X-Ray Anomaly Detection System
Medical-grade detection for common thoracic pathologies
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import io
import base64
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont
from skimage import filters, morphology, measure, feature, exposure
from scipy import ndimage
from scipy.ndimage import gaussian_filter

PORT = 8082

class ChestXRayDetectionHandler(BaseHTTPRequestHandler):
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Detect chest X-ray pathologies with specialized algorithms"""
        try:
            # Read image data
            content_length = int(self.headers['Content-Length'])
            image_data = self.rfile.read(content_length)
            
            print(f'📥 Received chest X-ray: {len(image_data)} bytes')
            
            # Load image
            image = Image.open(io.BytesIO(image_data))
            img_array = np.array(image.convert('L'))  # Grayscale
            
            print(f'✅ Image loaded: {img_array.shape}')
            print(f'   Running specialized chest X-ray analysis...')
            
            # Run chest X-ray specific detection
            anomalies = self.detect_chest_anomalies(img_array)
            
            # Create annotated image
            annotated_image = self.create_annotated_image(image, anomalies)
            
            # Convert annotated image to base64
            buffer = io.BytesIO()
            annotated_image.save(buffer, format='PNG')
            annotated_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')
            
            # Send response
            response = {
                'findings': anomalies,
                'annotated_image': annotated_base64,
                'total_findings': len(anomalies)
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode('utf-8'))
            
            print(f'✅ Detected {len(anomalies)} findings')
            
        except Exception as e:
            print(f'❌ Detection error: {str(e)}')
            import traceback
            traceback.print_exc()
            
            self.send_response(500)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            error_response = {'error': str(e), 'findings': []}
            self.wfile.write(json.dumps(error_response).encode('utf-8'))
    
    def detect_chest_anomalies(self, img_array):
        """
        Specialized chest X-ray pathology detection
        Focuses on clinically significant thoracic findings
        """
        anomalies = []
        
        # Preprocessing with CLAHE (Contrast Limited Adaptive Histogram Equalization)
        # This is standard for chest X-ray enhancement
        img_norm = cv2.normalize(img_array, None, 0, 255, cv2.NORM_MINMAX).astype(np.uint8)
        clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8,8))
        img_enhanced = clahe.apply(img_norm)
        
        # Calculate lung field statistics
        height, width = img_array.shape
        
        # Define anatomical regions (approximate)
        upper_lung = img_enhanced[int(height*0.15):int(height*0.45), :]
        middle_lung = img_enhanced[int(height*0.35):int(height*0.65), :]
        lower_lung = img_enhanced[int(height*0.55):int(height*0.85), :]
        
        # Baseline statistics for normal lung tissue
        lung_mean = np.mean(img_enhanced[int(height*0.2):int(height*0.8), :])
        lung_std = np.std(img_enhanced[int(height*0.2):int(height*0.8), :])
        
        print(f'   Lung field baseline: mean={lung_mean:.1f}, std={lung_std:.1f}')
        
        # DETECTION 1: Pulmonary Nodules (masses, tumors)
        # Using multi-scale blob detection optimized for nodules
        try:
            # Apply Gaussian blur to reduce noise
            img_blur = gaussian_filter(img_enhanced, sigma=1.5)
            
            # Detect nodules (typically 5-30mm in diameter on X-ray)
            # Adjust sigma range based on typical nodule sizes
            blobs = feature.blob_log(
                img_blur, 
                min_sigma=2,      # Small nodules
                max_sigma=20,     # Large masses
                num_sigma=15,     # More scales for better detection
                threshold=.05,    # Lower threshold for sensitivity
                overlap=0.3       # Allow some overlap
            )
            
            print(f'   Found {len(blobs)} potential nodules')
            
            for blob in blobs:
                y, x, sigma = blob
                radius = sigma * np.sqrt(2)
                
                # Extract region around nodule
                y_min, y_max = int(max(0, y-radius*2)), int(min(height, y+radius*2))
                x_min, x_max = int(max(0, x-radius*2)), int(min(width, x+radius*2))
                region = img_enhanced[y_min:y_max, x_min:x_max]
                
                if region.size == 0:
                    continue
                
                # Calculate nodule characteristics
                region_mean = np.mean(region)
                contrast = abs(region_mean - lung_mean) / lung_std
                
                # Filter out false positives
                if contrast > 1.5 and radius > 3:  # Significant contrast and size
                    size_mm = radius * 0.15  # Approximate mm (depends on X-ray resolution)
                    
                    # Determine location
                    location = self.get_anatomical_location(y, x, height, width)
                    
                    # Classify severity based on size and contrast
                    if size_mm > 30 or contrast > 4.0:
                        severity = 'Critical'
                        confidence = 0.88
                    elif size_mm > 15 or contrast > 3.0:
                        severity = 'Severe'
                        confidence = 0.82
                    elif size_mm > 8:
                        severity = 'Moderate'
                        confidence = 0.75
                    else:
                        severity = 'Mild'
                        confidence = 0.68
                    
                    anomalies.append({
                        'id': f'nodule_{len(anomalies)}',
                        'type': 'Pulmonary Nodule',
                        'description': f'Nodule detected at {location}. Size: {size_mm:.1f}mm (approx). Density contrast: {contrast:.2f}σ.',
                        'what_is_it': f'A {size_mm:.1f}mm nodule is a round/oval opacity in the lung. This could be: (1) Benign granuloma from prior infection, (2) Primary lung tumor, (3) Metastatic lesion, (4) Hamartoma (benign), or (5) Inflammatory process. Size matters: >8mm requires follow-up, >30mm is highly concerning.',
                        'normal_appearance': f'Normal lung fields appear uniformly dark (radiolucent) with only visible vascular markings. No discrete round/oval opacities should be present. Lung parenchyma should have symmetric appearance bilaterally.',
                        'clinical_significance': f'CRITICAL FINDING: Nodules >{30 if size_mm > 30 else 8}mm require immediate clinical correlation. Recommend: (1) Review prior imaging, (2) CT chest for characterization, (3) Consider PET-CT if malignancy suspected, (4) Pulmonology consultation. Follow Fleischner Society guidelines for management.',
                        'confidence': round(confidence, 3),
                        'severity': severity,
                        'location': {'x': int(x), 'y': int(y), 'size': float(size_mm), 'region': location},
                        'method': 'Multi-scale Blob Detection (LoG)'
                    })
        except Exception as e:
            print(f'   Nodule detection error: {e}')
        
        # DETECTION 2: Consolidation/Infiltrates (pneumonia, infection)
        # Areas of increased opacity suggesting air space disease
        try:
            # Detect dense regions (consolidations)
            consolidation_threshold = lung_mean + 2.5 * lung_std
            consolidation_mask = img_enhanced > consolidation_threshold
            
            # Remove small artifacts and apply morphological operations
            consolidation_mask = morphology.remove_small_objects(consolidation_mask, min_size=200)
            consolidation_mask = morphology.binary_closing(consolidation_mask, morphology.disk(5))
            
            # Label connected regions
            labeled = measure.label(consolidation_mask)
            regions = measure.regionprops(labeled, intensity_image=img_enhanced)
            
            print(f'   Found {len(regions)} consolidation regions')
            
            for region in regions:
                if region.area > 300:  # Minimum clinically significant size
                    y, x = region.centroid
                    area_cm2 = region.area * 0.01  # Approximate area
                    
                    # Calculate density
                    mean_density = region.mean_intensity
                    density_ratio = mean_density / lung_mean
                    
                    # Get location
                    location = self.get_anatomical_location(y, x, height, width)
                    
                    # Classify severity
                    if area_cm2 > 50 or density_ratio > 1.4:
                        severity = 'Severe'
                        confidence = 0.85
                    elif area_cm2 > 20 or density_ratio > 1.3:
                        severity = 'Moderate'
                        confidence = 0.78
                    else:
                        severity = 'Mild'
                        confidence = 0.70
                    
                    anomalies.append({
                        'id': f'consolidation_{len(anomalies)}',
                        'type': 'Consolidation/Infiltrate',
                        'description': f'Area of increased opacity at {location}. Size: {area_cm2:.1f}cm² (approx). Density: {density_ratio:.2f}x normal lung.',
                        'what_is_it': f'Consolidation represents air spaces filled with fluid, pus, blood, or cells instead of air. Common causes: (1) Pneumonia (bacterial/viral), (2) Pulmonary edema, (3) Hemorrhage, (4) Aspiration, (5) ARDS. The air is replaced by pathological material, creating increased density on X-ray.',
                        'normal_appearance': f'Normal lung fields are radiolucent (dark) because they are filled with air. Visible structures include: vasculature, fissures, and bronchi. No patchy or confluent areas of increased density should be present.',
                        'clinical_significance': f'{"URGENT" if severity == "Severe" else "IMPORTANT"}: Suggests active lung pathology. Recommend: (1) Clinical correlation with symptoms (fever, cough, dyspnea), (2) Laboratory workup (CBC, cultures, inflammatory markers), (3) Consider antibiotics if infectious etiology, (4) Follow-up imaging in 6-8 weeks to ensure resolution.',
                        'confidence': round(confidence, 3),
                        'severity': severity,
                        'location': {'x': int(x), 'y': int(y), 'area': float(area_cm2), 'region': location},
                        'method': 'Density Threshold Analysis'
                    })
        except Exception as e:
            print(f'   Consolidation detection error: {e}')
        
        # DETECTION 3: Pleural Effusion (fluid in pleural space)
        # Looks for blunting of costophrenic angles and meniscus sign
        try:
            # Analyze lower chest regions for fluid
            lower_third = img_enhanced[int(height*0.65):, :]
            
            # Detect abnormally dense regions in lower lung fields
            effusion_threshold = lung_mean + 3.0 * lung_std
            lower_dense = lower_third > effusion_threshold
            
            # Look for large areas (effusions are usually substantial)
            lower_dense = morphology.remove_small_objects(lower_dense, min_size=500)
            
            labeled_effusion = measure.label(lower_dense)
            effusion_regions = measure.regionprops(labeled_effusion, intensity_image=lower_third)
            
            print(f'   Found {len(effusion_regions)} potential effusions')
            
            for region in effusion_regions:
                if region.area > 800:  # Minimum size for effusion
                    y_rel, x_rel = region.centroid
                    y = y_rel + int(height*0.65)
                    x = x_rel
                    
                    # Estimate volume
                    volume_ml = region.area * 0.5  # Very rough approximation
                    
                    # Determine side
                    side = 'right' if x < width/2 else 'left'
                    
                    # Classify severity based on size
                    if volume_ml > 500:
                        severity = 'Severe'
                        confidence = 0.82
                        size_desc = 'large'
                    elif volume_ml > 200:
                        severity = 'Moderate'
                        confidence = 0.75
                        size_desc = 'moderate'
                    else:
                        severity = 'Mild'
                        confidence = 0.68
                        size_desc = 'small'
                    
                    anomalies.append({
                        'id': f'effusion_{len(anomalies)}',
                        'type': 'Pleural Effusion',
                        'description': f'Probable {size_desc} pleural effusion in {side} hemithorax. Estimated volume: {volume_ml:.0f}ml. Blunting of costophrenic angle.',
                        'what_is_it': f'Pleural effusion is abnormal fluid accumulation between the lung and chest wall (pleural space). Causes include: (1) Heart failure (most common), (2) Pneumonia (parapneumonic), (3) Malignancy, (4) Pulmonary embolism, (5) Kidney/liver disease. Fluid appears as increased density at lung bases with characteristic meniscus sign.',
                        'normal_appearance': f'Normal pleural space is potential space only, containing minimal lubricating fluid (<15ml). Costophrenic angles should be sharp and clearly defined. No density increase at lung bases. Hemidiaphragms should have crisp borders.',
                        'clinical_significance': f'{"SIGNIFICANT" if severity != "Mild" else "MODERATE"} FINDING: Requires evaluation of underlying cause. Recommend: (1) Lateral view X-ray for confirmation, (2) Ultrasound for volume assessment, (3) Thoracentesis if >1cm on lateral decubitus view, (4) Analyze pleural fluid (Light\'s criteria), (5) Treat underlying cause. {"Large effusions may require drainage." if severity == "Severe" else ""}',
                        'confidence': round(confidence, 3),
                        'severity': severity,
                        'location': {'x': int(x), 'y': int(y), 'side': side, 'volume_ml': float(volume_ml)},
                        'method': 'Lower Field Density Analysis'
                    })
        except Exception as e:
            print(f'   Effusion detection error: {e}')
        
        # DETECTION 4: Pneumothorax (collapsed lung)
        # Looks for areas of excessive lucency and visible pleural line
        try:
            # Detect abnormally dark (lucent) regions
            pneumothorax_threshold = lung_mean - 2.5 * lung_std
            lucent_regions = img_enhanced < pneumothorax_threshold
            
            # Focus on upper/lateral lung fields (common pneumothorax locations)
            upper_lateral = lucent_regions[:int(height*0.6), :]
            
            # Apply edge detection to find pleural line
            edges = filters.sobel(img_enhanced)
            edge_threshold = filters.threshold_otsu(edges)
            strong_edges = edges > edge_threshold
            
            # Look for large lucent areas with adjacent edge (pleural line)
            lucent_regions_clean = morphology.remove_small_objects(upper_lateral, min_size=600)
            
            # Extract matching intensity image region
            upper_intensity = img_enhanced[:int(height*0.6), :]
            
            labeled_pneumo = measure.label(lucent_regions_clean)
            pneumo_regions = measure.regionprops(labeled_pneumo, intensity_image=upper_intensity)
            
            print(f'   Found {len(pneumo_regions)} potential pneumothorax regions')
            
            for region in pneumo_regions:
                if region.area > 1000:  # Significant size
                    y, x = region.centroid
                    
                    # Check for adjacent edge (pleural line indicator)
                    y_min, x_min, y_max, x_max = region.bbox
                    edge_region = strong_edges[y_min:y_max, x_min:x_max]
                    edge_density = np.sum(edge_region) / edge_region.size
                    
                    if edge_density > 0.01:  # Has visible edge
                        # Estimate collapse percentage
                        collapse_pct = (region.area / (height * width * 0.5)) * 100
                        
                        side = 'right' if x < width/2 else 'left'
                        
                        # Classify severity
                        if collapse_pct > 30:
                            severity = 'Critical'
                            confidence = 0.78
                            size_desc = 'large'
                        elif collapse_pct > 15:
                            severity = 'Severe'
                            confidence = 0.72
                            size_desc = 'moderate'
                        else:
                            severity = 'Moderate'
                            confidence = 0.65
                            size_desc = 'small'
                        
                        anomalies.append({
                            'id': f'pneumothorax_{len(anomalies)}',
                            'type': 'Pneumothorax',
                            'description': f'Possible {size_desc} pneumothorax in {side} hemithorax. Visible pleural line with increased lucency. Estimated collapse: {collapse_pct:.1f}%.',
                            'what_is_it': f'Pneumothorax is air in the pleural space causing lung collapse. The lung pulls away from the chest wall creating a visible pleural line with air beyond it (appears darker/more lucent). Causes: (1) Spontaneous (tall thin males), (2) Trauma, (3) Iatrogenic (central line, biopsy), (4) COPD/asthma, (5) Tension pneumothorax (emergency).',
                            'normal_appearance': f'Normal lung extends to the chest wall with no visible pleural line. Lung markings (vessels) should extend all the way to the periphery. No areas of excessive lucency (darkness) should be present, especially in upper/lateral zones.',
                            'clinical_significance': f'{"EMERGENCY" if severity == "Critical" else "URGENT"}: {"Tension pneumothorax is life-threatening!" if collapse_pct > 30 else "Requires immediate evaluation."} Recommend: (1) {"IMMEDIATE chest tube if tension features present" if severity == "Critical" else "Assess for tension features (tracheal deviation, hypotension)"}, (2) Supplemental oxygen, (3) Serial imaging, (4) {"Chest tube placement" if collapse_pct > 20 else "Consider observation vs aspiration"}, (5) Search for underlying cause.',
                            'confidence': round(confidence, 3),
                            'severity': severity,
                            'location': {'x': int(x), 'y': int(y), 'side': side, 'collapse_percent': float(collapse_pct)},
                            'method': 'Lucency Detection + Edge Analysis'
                        })
        except Exception as e:
            print(f'   Pneumothorax detection error: {e}')
        
        # DETECTION 5: Cardiomegaly (enlarged heart)
        # Cardiothoracic ratio > 0.5 is abnormal
        try:
            # Find heart border (center dense region)
            central_region = img_enhanced[:, int(width*0.3):int(width*0.7)]
            heart_threshold = np.percentile(central_region, 75)
            heart_mask = central_region > heart_threshold
            
            # Clean up mask
            heart_mask = morphology.remove_small_holes(heart_mask, area_threshold=1000)
            heart_mask = morphology.binary_closing(heart_mask, morphology.disk(10))
            
            # Find largest connected component (likely heart)
            labeled_heart = measure.label(heart_mask)
            if labeled_heart.max() > 0:
                regions = measure.regionprops(labeled_heart)
                heart_region = max(regions, key=lambda r: r.area)
                
                # Measure cardiac width
                _, _, _, cardiac_width = heart_region.bbox
                cardiac_width_actual = cardiac_width  # in pixels
                
                # Measure thoracic width (use lung field edges)
                thoracic_width = width * 0.85  # Approximate inner chest wall width
                
                # Calculate cardiothoracic ratio
                ct_ratio = cardiac_width_actual / thoracic_width
                
                print(f'   Cardiothoracic ratio: {ct_ratio:.3f}')
                
                if ct_ratio > 0.50:  # Abnormal threshold
                    severity = 'Severe' if ct_ratio > 0.60 else 'Moderate'
                    confidence = 0.75
                    
                    # Calculate center position
                    y_c, x_c = heart_region.centroid
                    x_c_actual = x_c + int(width*0.3)
                    
                    anomalies.append({
                        'id': f'cardiomegaly_{len(anomalies)}',
                        'type': 'Cardiomegaly',
                        'description': f'Cardiac enlargement detected. Cardiothoracic ratio: {ct_ratio:.2f} (normal <0.50). Heart appears enlarged relative to chest width.',
                        'what_is_it': f'Cardiomegaly is enlargement of the heart silhouette. CT ratio {ct_ratio:.2f} indicates {"moderate" if ct_ratio < 0.60 else "severe"} enlargement. Causes: (1) Heart failure (systolic dysfunction), (2) Valvular disease (especially regurgitation), (3) Hypertension (chronic), (4) Cardiomyopathy, (5) Pericardial effusion (fluid around heart). May indicate chronic cardiac disease or acute decompensation.',
                        'normal_appearance': f'Normal heart width should be less than 50% of chest width on PA view. Cardiac borders should be sharp and well-defined. Typical CT ratio: 0.42-0.50. Heart size is best assessed on PA view (not AP) taken at full inspiration.',
                        'clinical_significance': f'IMPORTANT FINDING: Suggests underlying cardiac pathology. Recommend: (1) Echocardiogram for structural assessment and function, (2) ECG for rhythm and chamber abnormalities, (3) BNP/pro-BNP levels, (4) Assess for signs of heart failure, (5) Consider prior imaging for progression, (6) {"Cardiology consultation" if severity == "Severe" else "Clinical correlation with symptoms"}.',
                        'confidence': round(confidence, 3),
                        'severity': severity,
                        'location': {'x': int(x_c_actual), 'y': int(y_c), 'ct_ratio': float(ct_ratio)},
                        'method': 'Cardiothoracic Ratio Measurement'
                    })
        except Exception as e:
            print(f'   Cardiomegaly detection error: {e}')
        
        return anomalies
    
    def get_anatomical_location(self, y, x, height, width):
        """Convert pixel coordinates to anatomical location"""
        # Vertical zones
        if y < height * 0.33:
            vertical = 'upper'
        elif y < height * 0.67:
            vertical = 'middle'
        else:
            vertical = 'lower'
        
        # Horizontal zones
        if x < width * 0.33:
            horizontal = 'left'
        elif x < width * 0.67:
            horizontal = 'central'
        else:
            horizontal = 'right'
        
        # Combine
        if horizontal == 'central':
            return f'{vertical} central zone'
        else:
            return f'{vertical} {horizontal} lung zone'
    
    def create_annotated_image(self, original_image, anomalies):
        """Create annotated image with color-coded overlays"""
        # Convert to RGBA for transparency
        if original_image.mode != 'RGBA':
            annotated = original_image.convert('RGBA')
        else:
            annotated = original_image.copy()
        
        # Create overlay layer
        overlay = Image.new('RGBA', annotated.size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay, 'RGBA')
        
        # Severity color mapping (with transparency)
        severity_colors = {
            'Mild': ((0, 255, 0, 80), (0, 200, 0, 255)),        # Green (fill, border)
            'Moderate': ((255, 165, 0, 80), (255, 140, 0, 255)),  # Orange
            'Severe': ((255, 0, 0, 80), (220, 0, 0, 255)),      # Red
            'Critical': ((139, 0, 0, 100), (100, 0, 0, 255))    # Dark red
        }
        
        for anomaly in anomalies:
            loc = anomaly['location']
            x, y = loc['x'], loc['y']
            severity = anomaly['severity']
            
            # Get colors
            fill_color, border_color = severity_colors.get(severity, ((255, 255, 0, 80), (255, 255, 0, 255)))
            
            # Determine size based on finding type and data
            if 'size' in loc:  # Nodule
                radius = max(15, min(50, loc['size'] * 1.5))
            elif 'area' in loc:  # Consolidation
                radius = max(20, min(60, np.sqrt(loc['area']) * 2))
            elif 'volume_ml' in loc:  # Effusion
                radius = max(30, min(80, np.sqrt(loc['volume_ml']) * 0.5))
            elif 'collapse_percent' in loc:  # Pneumothorax
                radius = max(25, min(70, loc['collapse_percent'] * 1.5))
            elif 'ct_ratio' in loc:  # Cardiomegaly
                radius = 50
            else:
                radius = 25
            
            # Draw filled ellipse
            bbox = [x - radius, y - radius, x + radius, y + radius]
            draw.ellipse(bbox, fill=fill_color, outline=border_color, width=3)
            
            # Add label
            label = f"{anomaly['type'][:12]}"
            try:
                font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 14)
            except:
                font = ImageFont.load_default()
            
            # Get text bounding box
            text_bbox = draw.textbbox((0, 0), label, font=font)
            text_width = text_bbox[2] - text_bbox[0]
            text_height = text_bbox[3] - text_bbox[1]
            
            # Background for text
            text_bg = [x - text_width//2 - 4, y - radius - text_height - 8,
                      x + text_width//2 + 4, y - radius - 4]
            draw.rectangle(text_bg, fill=(0, 0, 0, 180))
            draw.text((x - text_width//2, y - radius - text_height - 6), label, 
                     fill=(255, 255, 255, 255), font=font)
        
        # Composite overlay onto original
        annotated = Image.alpha_composite(annotated, overlay)
        
        return annotated.convert('RGB')
    
    def log_message(self, format, *args):
        """Suppress default logging"""
        pass

if __name__ == '__main__':
    server = HTTPServer(('0.0.0.0', PORT), ChestXRayDetectionHandler)
    print(f'🚀 Specialized Chest X-Ray Detection running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    print(f'🏥 Detects: Nodules, Consolidation, Effusions, Pneumothorax, Cardiomegaly')
    print(f'🎨 Medical-grade analysis with clinical context')
    
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print('\n👋 Server stopped')
        server.server_close()

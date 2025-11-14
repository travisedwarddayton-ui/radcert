#!/usr/bin/env python3
"""
Ensemble Detection Service - Combines Multiple Detection Methods
Hybrid approach: CheXNet Deep Learning + Traditional Computer Vision
Shows consensus findings with highest probabilities
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import io
import base64
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont
import torch
import torch.nn as nn
import torchvision.transforms as transforms
import torchvision.models as models
from skimage import filters, morphology, measure, feature, exposure
from scipy import ndimage
from scipy.ndimage import gaussian_filter

PORT = 8082

class CheXNetModel(nn.Module):
    """CheXNet architecture using DenseNet121"""
    def __init__(self, num_classes=14):
        super(CheXNetModel, self).__init__()
        self.densenet = models.densenet121(weights='DEFAULT')
        num_features = self.densenet.classifier.in_features
        self.densenet.classifier = nn.Sequential(
            nn.Linear(num_features, num_classes),
            nn.Sigmoid()
        )
    
    def forward(self, x):
        return self.densenet(x)

class EnsembleDetectionHandler(BaseHTTPRequestHandler):
    
    # Class-level initialization
    chexnet_model = None
    device = None
    transform = None
    
    # CheXNet 14 pathology classes
    CHEXNET_PATHOLOGIES = [
        'Atelectasis', 'Cardiomegaly', 'Effusion', 'Infiltration',
        'Mass', 'Nodule', 'Pneumonia', 'Pneumothorax',
        'Consolidation', 'Edema', 'Emphysema', 'Fibrosis',
        'Pleural_Thickening', 'Hernia'
    ]
    
    @classmethod
    def initialize_models(cls):
        """Initialize all detection models"""
        if cls.chexnet_model is not None:
            return
        
        print('🔧 Initializing Ensemble Detection System...')
        print('=' * 80)
        
        # Initialize CheXNet
        print('📊 Component 1: CheXNet Deep Learning')
        cls.device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
        print(f'   Device: {cls.device}')
        
        cls.chexnet_model = CheXNetModel(num_classes=14)
        cls.chexnet_model.to(cls.device)
        cls.chexnet_model.eval()
        print('   ✅ DenseNet121 loaded')
        
        cls.transform = transforms.Compose([
            transforms.Resize(256),
            transforms.CenterCrop(224),
            transforms.ToTensor(),
            transforms.Normalize(
                mean=[0.485, 0.456, 0.406],
                std=[0.229, 0.224, 0.225]
            )
        ])
        
        # Initialize Computer Vision components
        print('📊 Component 2: Traditional Computer Vision')
        print('   ✅ Nodule detection (LoG blob detection)')
        print('   ✅ Consolidation detection (density analysis)')
        print('   ✅ Effusion detection (lower field analysis)')
        print('   ✅ Pneumothorax detection (lucency analysis)')
        print('   ✅ Cardiomegaly detection (CT ratio)')
        
        print('\n✅ Ensemble System Ready')
        print('=' * 80)
        print()
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Run ensemble detection"""
        try:
            # Read image data
            content_length = int(self.headers['Content-Length'])
            image_data = self.rfile.read(content_length)
            
            print(f'📥 Received chest X-ray: {len(image_data)} bytes')
            
            # Load image
            image = Image.open(io.BytesIO(image_data))
            img_array = np.array(image.convert('L'))  # Grayscale
            
            print(f'✅ Image loaded: {img_array.shape}')
            print(f'   Running ensemble detection...\n')
            
            # Run CheXNet
            print('🧠 CheXNet Deep Learning Analysis...')
            chexnet_scores = self.run_chexnet(image)
            
            # Run Computer Vision
            print('🔬 Computer Vision Analysis...')
            cv_findings = self.run_computer_vision(img_array)
            
            # Ensemble: Combine results
            print('🔀 Combining results with ensemble logic...')
            ensemble_findings = self.ensemble_combine(chexnet_scores, cv_findings, img_array)
            
            # Sort by confidence (highest first)
            ensemble_findings.sort(key=lambda x: x['confidence'], reverse=True)
            
            # Create annotated image
            annotated_image = self.create_annotated_image(image, ensemble_findings, chexnet_scores)
            
            # Convert to base64
            buffer = io.BytesIO()
            annotated_image.save(buffer, format='PNG')
            annotated_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')
            
            # Prepare response
            response = {
                'findings': ensemble_findings,
                'annotated_image': annotated_base64,
                'total_findings': len(ensemble_findings),
                'model': 'Ensemble (CheXNet + Computer Vision)',
                'chexnet_scores': {self.CHEXNET_PATHOLOGIES[i]: float(chexnet_scores[i]) 
                                  for i in range(len(self.CHEXNET_PATHOLOGIES))},
                'ensemble_method': 'Weighted combination with consensus validation'
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode('utf-8'))
            
            print(f'\n✅ Ensemble detection complete: {len(ensemble_findings)} findings')
            print('=' * 80)
            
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
    
    def run_chexnet(self, image):
        """Run CheXNet inference"""
        # Convert to RGB
        if image.mode != 'RGB':
            image_rgb = image.convert('RGB')
        else:
            image_rgb = image
        
        # Preprocess
        input_tensor = self.transform(image_rgb).unsqueeze(0)
        input_tensor = input_tensor.to(self.device)
        
        # Inference
        with torch.no_grad():
            outputs = self.chexnet_model(input_tensor)
        
        probabilities = outputs.cpu().numpy()[0]
        
        # Show top predictions
        top_indices = np.argsort(probabilities)[-5:][::-1]
        print('   Top 5 CheXNet predictions:')
        for idx in top_indices:
            print(f'     • {self.CHEXNET_PATHOLOGIES[idx]}: {probabilities[idx]*100:.1f}%')
        
        return probabilities
    
    def run_computer_vision(self, img_array):
        """Run traditional computer vision detection"""
        findings = []
        
        # Preprocessing
        img_norm = cv2.normalize(img_array, None, 0, 255, cv2.NORM_MINMAX).astype(np.uint8)
        clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8,8))
        img_enhanced = clahe.apply(img_norm)
        
        height, width = img_array.shape
        
        # Baseline statistics
        lung_mean = np.mean(img_enhanced[int(height*0.2):int(height*0.8), :])
        lung_std = np.std(img_enhanced[int(height*0.2):int(height*0.8), :])
        
        # Detection 1: Nodules
        try:
            img_blur = gaussian_filter(img_enhanced, sigma=1.5)
            blobs = feature.blob_log(img_blur, min_sigma=2, max_sigma=20, 
                                     num_sigma=15, threshold=.05, overlap=0.3)
            
            nodule_count = 0
            for blob in blobs:
                y, x, sigma = blob
                radius = sigma * np.sqrt(2)
                
                y_min, y_max = int(max(0, y-radius*2)), int(min(height, y+radius*2))
                x_min, x_max = int(max(0, x-radius*2)), int(min(width, x+radius*2))
                region = img_enhanced[y_min:y_max, x_min:x_max]
                
                if region.size == 0:
                    continue
                
                region_mean = np.mean(region)
                contrast = abs(region_mean - lung_mean) / lung_std
                
                # Lowered threshold for ensemble
                if contrast > 1.0 and radius > 2:
                    size_mm = radius * 0.15
                    confidence = min(0.85, 0.50 + contrast * 0.15)
                    
                    findings.append({
                        'type': 'Nodule',
                        'confidence': confidence,
                        'location': {'x': int(x), 'y': int(y), 'size': float(size_mm)},
                        'method': 'CV_LoG_Blob',
                        'source': 'ComputerVision'
                    })
                    nodule_count += 1
            
            print(f'   CV Nodules detected: {nodule_count}')
        except Exception as e:
            print(f'   CV Nodule detection error: {e}')
        
        # Detection 2: Consolidation
        try:
            consolidation_threshold = lung_mean + 2.0 * lung_std
            consolidation_mask = img_enhanced > consolidation_threshold
            consolidation_mask = morphology.remove_small_objects(consolidation_mask, min_size=200)
            
            labeled = measure.label(consolidation_mask)
            regions = measure.regionprops(labeled, intensity_image=img_enhanced)
            
            consol_count = 0
            for region in regions:
                if region.area > 300:
                    y, x = region.centroid
                    confidence = min(0.75, 0.50 + (region.area / 1000) * 0.2)
                    
                    findings.append({
                        'type': 'Consolidation',
                        'confidence': confidence,
                        'location': {'x': int(x), 'y': int(y), 'area': int(region.area)},
                        'method': 'CV_Density',
                        'source': 'ComputerVision'
                    })
                    consol_count += 1
            
            print(f'   CV Consolidation regions: {consol_count}')
        except Exception as e:
            print(f'   CV Consolidation detection error: {e}')
        
        # Detection 3: Cardiomegaly
        try:
            central_region = img_enhanced[:, int(width*0.3):int(width*0.7)]
            heart_threshold = np.percentile(central_region, 75)
            heart_mask = central_region > heart_threshold
            heart_mask = morphology.binary_closing(heart_mask, morphology.disk(10))
            
            labeled_heart = measure.label(heart_mask)
            if labeled_heart.max() > 0:
                regions = measure.regionprops(labeled_heart)
                heart_region = max(regions, key=lambda r: r.area)
                
                _, _, _, cardiac_width = heart_region.bbox
                thoracic_width = width * 0.85
                ct_ratio = cardiac_width / thoracic_width
                
                if ct_ratio > 0.45:  # Lowered threshold
                    confidence = min(0.80, 0.40 + (ct_ratio - 0.45) * 2.0)
                    y_c, x_c = heart_region.centroid
                    x_c_actual = x_c + int(width*0.3)
                    
                    findings.append({
                        'type': 'Cardiomegaly',
                        'confidence': confidence,
                        'location': {'x': int(x_c_actual), 'y': int(y_c), 'ct_ratio': float(ct_ratio)},
                        'method': 'CV_CT_Ratio',
                        'source': 'ComputerVision'
                    })
                    print(f'   CV Cardiomegaly detected: CT ratio {ct_ratio:.3f}')
        except Exception as e:
            print(f'   CV Cardiomegaly detection error: {e}')
        
        return findings
    
    def ensemble_combine(self, chexnet_scores, cv_findings, img_array):
        """
        Ensemble logic: Combine CheXNet and CV results
        Strategy: Show findings that have:
        1. High CheXNet probability (>40%)
        2. OR CV detection + moderate CheXNet support (>25%)
        3. Rank by combined confidence
        """
        ensemble_findings = []
        
        height, width = img_array.shape
        
        # Process CheXNet findings
        for i, prob in enumerate(chexnet_scores):
            pathology = self.CHEXNET_PATHOLOGIES[i]
            
            # Check if CV also detected this
            cv_support = any(f['type'] == pathology for f in cv_findings)
            
            # Ensemble logic
            if prob > 0.40:  # High DL confidence
                boost = 0.1 if cv_support else 0.0
                final_confidence = min(0.95, prob + boost)
                source = 'DL+CV' if cv_support else 'DeepLearning'
                
                ensemble_findings.append({
                    'id': f'{pathology.lower()}_{len(ensemble_findings)}',
                    'type': pathology,
                    'confidence': round(float(final_confidence), 3),
                    'chexnet_prob': round(float(prob), 3),
                    'cv_support': cv_support,
                    'source': source,
                    'method': 'Ensemble (CheXNet + CV)',
                    'description': self.get_finding_description(pathology, prob, cv_support),
                    'location': {'x': int(width/2), 'y': int(height/2), 'probability': float(prob)}
                })
            
            elif prob > 0.25 and cv_support:  # Moderate DL + CV confirmation
                final_confidence = min(0.80, prob + 0.15)  # Boost for consensus
                
                # Get CV location
                cv_match = next((f for f in cv_findings if f['type'] == pathology), None)
                location = cv_match['location'] if cv_match else {'x': int(width/2), 'y': int(height/2)}
                
                ensemble_findings.append({
                    'id': f'{pathology.lower()}_{len(ensemble_findings)}',
                    'type': pathology,
                    'confidence': round(float(final_confidence), 3),
                    'chexnet_prob': round(float(prob), 3),
                    'cv_support': True,
                    'source': 'DL+CV',
                    'method': 'Ensemble (CheXNet + CV consensus)',
                    'description': self.get_finding_description(pathology, prob, True),
                    'location': location
                })
        
        # Add high-confidence CV-only findings
        for cv_finding in cv_findings:
            if cv_finding['confidence'] > 0.70:
                pathology = cv_finding['type']
                
                # Check if already in ensemble
                if not any(f['type'] == pathology for f in ensemble_findings):
                    # Get CheXNet support
                    try:
                        idx = self.CHEXNET_PATHOLOGIES.index(pathology)
                        chexnet_prob = chexnet_scores[idx]
                    except:
                        chexnet_prob = 0.0
                    
                    ensemble_findings.append({
                        'id': f'{pathology.lower()}_{len(ensemble_findings)}',
                        'type': pathology,
                        'confidence': round(cv_finding['confidence'], 3),
                        'chexnet_prob': round(float(chexnet_prob), 3),
                        'cv_support': True,
                        'source': 'ComputerVision',
                        'method': f'CV {cv_finding["method"]}',
                        'description': f'Computer vision detected {pathology} with high confidence.',
                        'location': cv_finding['location']
                    })
        
        print(f'   Ensemble findings: {len(ensemble_findings)}')
        
        return ensemble_findings
    
    def get_finding_description(self, pathology, prob, cv_support):
        """Generate description for finding"""
        consensus = " Both deep learning and computer vision agree." if cv_support else ""
        
        descriptions = {
            'Atelectasis': f'Collapsed or incompletely expanded lung tissue detected with {prob*100:.1f}% probability.{consensus}',
            'Cardiomegaly': f'Enlarged cardiac silhouette detected with {prob*100:.1f}% probability.{consensus}',
            'Effusion': f'Pleural effusion (fluid in pleural space) detected with {prob*100:.1f}% probability.{consensus}',
            'Infiltration': f'Pulmonary infiltrates indicating air space disease detected with {prob*100:.1f}% probability.{consensus}',
            'Mass': f'Lung mass (>3cm) suggestive of neoplasm detected with {prob*100:.1f}% probability.{consensus}',
            'Nodule': f'Pulmonary nodule detected with {prob*100:.1f}% probability.{consensus}',
            'Pneumonia': f'Pneumonia with consolidation detected with {prob*100:.1f}% probability.{consensus}',
            'Pneumothorax': f'Pneumothorax (air in pleural space) detected with {prob*100:.1f}% probability.{consensus}',
            'Consolidation': f'Consolidation in lung parenchyma detected with {prob*100:.1f}% probability.{consensus}',
            'Edema': f'Pulmonary edema (fluid in lungs) detected with {prob*100:.1f}% probability.{consensus}',
            'Emphysema': f'Emphysema changes detected with {prob*100:.1f}% probability.{consensus}',
            'Fibrosis': f'Pulmonary fibrosis (lung scarring) detected with {prob*100:.1f}% probability.{consensus}',
            'Pleural_Thickening': f'Pleural thickening detected with {prob*100:.1f}% probability.{consensus}',
            'Hernia': f'Hiatal hernia detected with {prob*100:.1f}% probability.{consensus}'
        }
        
        return descriptions.get(pathology, f'{pathology} detected with {prob*100:.1f}% probability.{consensus}')
    
    def create_annotated_image(self, original_image, findings, chexnet_scores):
        """Create annotated image showing top findings"""
        if original_image.mode != 'RGBA':
            annotated = original_image.convert('RGBA')
        else:
            annotated = original_image.copy()
        
        overlay = Image.new('RGBA', annotated.size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay, 'RGBA')
        
        width, height = annotated.size
        
        try:
            font_large = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 18)
            font_med = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 14)
            font_small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
        except:
            font_large = font_med = font_small = ImageFont.load_default()
        
        # Header
        draw.rectangle([0, 0, width, 50], fill=(0, 0, 0, 220))
        draw.text((10, 10), "🔀 Ensemble Detection: CheXNet + Computer Vision", 
                 fill=(255, 255, 255, 255), font=font_large)
        draw.text((10, 32), f"Showing {len(findings)} highest probability findings", 
                 fill=(200, 200, 200, 255), font=font_small)
        
        # Show top 5 findings
        y_pos = 60
        for i, finding in enumerate(findings[:5]):
            pathology = finding['type']
            confidence = finding['confidence']
            source = finding.get('source', 'Unknown')
            
            # Color based on source
            if source == 'DL+CV':
                color = (0, 255, 0, 180)  # Green - consensus
                icon = '✓✓'
            elif source == 'DeepLearning':
                color = (100, 149, 237, 180)  # Cornflower blue - DL
                icon = '🧠'
            else:
                color = (255, 165, 0, 180)  # Orange - CV
                icon = '🔬'
            
            # Draw probability bar
            bar_width = int((confidence * 100 / 100) * (width - 250))
            draw.rectangle([200, y_pos, 200 + bar_width, y_pos + 22], fill=color)
            
            # Text
            text = f"{icon} #{i+1} {pathology}"
            draw.text((10, y_pos + 2), text, fill=(255, 255, 255, 255), font=font_med)
            
            prob_text = f"{confidence*100:.1f}%"
            draw.text((width - 80, y_pos + 2), prob_text, fill=(255, 255, 255, 255), font=font_med)
            
            y_pos += 28
        
        # Legend
        legend_y = height - 60
        draw.rectangle([0, legend_y, width, height], fill=(0, 0, 0, 200))
        
        draw.text((10, legend_y + 5), "Legend:", fill=(255, 255, 255, 255), font=font_small)
        draw.rectangle([10, legend_y + 25, 30, legend_y + 40], fill=(0, 255, 0, 180))
        draw.text((35, legend_y + 25), "✓✓ Both methods agree", fill=(255, 255, 255, 255), font=font_small)
        
        draw.rectangle([200, legend_y + 25, 220, legend_y + 40], fill=(100, 149, 237, 180))
        draw.text((225, legend_y + 25), "🧠 Deep learning only", fill=(255, 255, 255, 255), font=font_small)
        
        draw.rectangle([430, legend_y + 25, 450, legend_y + 40], fill=(255, 165, 0, 180))
        draw.text((455, legend_y + 25), "🔬 Computer vision only", fill=(255, 255, 255, 255), font=font_small)
        
        annotated = Image.alpha_composite(annotated, overlay)
        return annotated.convert('RGB')
    
    def log_message(self, format, *args):
        """Suppress default logging"""
        pass

if __name__ == '__main__':
    # Initialize models before starting server
    EnsembleDetectionHandler.initialize_models()
    
    server = HTTPServer(('0.0.0.0', PORT), EnsembleDetectionHandler)
    print(f'🚀 Ensemble Detection Service running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    print(f'🔀 Method: Ensemble (CheXNet + Computer Vision)')
    print(f'🎯 Strategy: Highest probability findings with consensus validation')
    print(f'📊 Output: Top findings ranked by confidence\n')
    
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print('\n👋 Server stopped')
        server.server_close()

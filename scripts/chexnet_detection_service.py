#!/usr/bin/env python3
"""
CheXNet-Based Chest X-Ray Pathology Detection
Using DenseNet121 architecture for multi-label classification
Based on Stanford CheXNet paper (Rajpurkar et al., 2017)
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
from skimage import measure, morphology

PORT = 8082

class CheXNetModel(nn.Module):
    """
    CheXNet architecture using DenseNet121
    Multi-label classification for 14 chest pathologies
    """
    def __init__(self, num_classes=14):
        super(CheXNetModel, self).__init__()
        # Use pre-trained DenseNet121
        self.densenet = models.densenet121(weights='DEFAULT')
        # Replace final layer for 14 pathology classes
        num_features = self.densenet.classifier.in_features
        self.densenet.classifier = nn.Sequential(
            nn.Linear(num_features, num_classes),
            nn.Sigmoid()  # Multi-label classification
        )
    
    def forward(self, x):
        return self.densenet(x)

class CheXNetHandler(BaseHTTPRequestHandler):
    
    # Class-level model initialization
    model = None
    device = None
    transform = None
    
    # CheXNet 14 pathology classes (from original paper)
    PATHOLOGIES = [
        'Atelectasis',      # Collapsed lung tissue
        'Cardiomegaly',     # Enlarged heart
        'Effusion',         # Pleural effusion (fluid)
        'Infiltration',     # Infiltrates/consolidation
        'Mass',             # Lung mass/tumor
        'Nodule',           # Pulmonary nodule
        'Pneumonia',        # Pneumonia
        'Pneumothorax',     # Collapsed lung
        'Consolidation',    # Consolidation
        'Edema',            # Pulmonary edema
        'Emphysema',        # Emphysema
        'Fibrosis',         # Fibrosis
        'Pleural_Thickening', # Pleural thickening
        'Hernia'            # Hiatal hernia
    ]
    
    @classmethod
    def initialize_model(cls):
        """Initialize CheXNet model once for the class"""
        if cls.model is not None:
            return
        
        print('🔧 Initializing CheXNet model...')
        
        # Set device
        cls.device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
        print(f'   Using device: {cls.device}')
        
        # Create model
        cls.model = CheXNetModel(num_classes=14)
        cls.model.to(cls.device)
        cls.model.eval()
        
        print('   ✅ Model architecture loaded (DenseNet121)')
        print('   ⚠️  Using ImageNet pre-trained weights (not CheXNet-specific)')
        print('   💡 For clinical use, load actual CheXNet weights from Stanford')
        
        # Image preprocessing (CheXNet standard)
        cls.transform = transforms.Compose([
            transforms.Resize(256),
            transforms.CenterCrop(224),
            transforms.ToTensor(),
            transforms.Normalize(
                mean=[0.485, 0.456, 0.406],
                std=[0.229, 0.224, 0.225]
            )
        ])
        
        print('✅ CheXNet initialization complete\n')
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Detect pathologies using CheXNet"""
        try:
            # Read image data
            content_length = int(self.headers['Content-Length'])
            image_data = self.rfile.read(content_length)
            
            print(f'📥 Received chest X-ray: {len(image_data)} bytes')
            
            # Load image
            image = Image.open(io.BytesIO(image_data))
            
            # Convert to RGB (CheXNet expects 3 channels)
            if image.mode != 'RGB':
                image_rgb = image.convert('RGB')
            else:
                image_rgb = image
            
            print(f'✅ Image loaded: {image_rgb.size}')
            print(f'   Running CheXNet inference...')
            
            # Run CheXNet inference
            pathology_scores = self.run_inference(image_rgb)
            
            # Convert to findings
            findings = self.scores_to_findings(pathology_scores)
            
            # Create annotated image with CAM-like visualization
            annotated_image = self.create_annotated_image(image, findings, pathology_scores)
            
            # Convert annotated image to base64
            buffer = io.BytesIO()
            annotated_image.save(buffer, format='PNG')
            annotated_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')
            
            # Send response
            response = {
                'findings': findings,
                'annotated_image': annotated_base64,
                'total_findings': len(findings),
                'model': 'CheXNet (DenseNet121)',
                'pathology_scores': {self.PATHOLOGIES[i]: float(pathology_scores[i]) 
                                    for i in range(len(self.PATHOLOGIES))}
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode('utf-8'))
            
            print(f'✅ Detected {len(findings)} significant findings')
            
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
    
    def run_inference(self, image):
        """
        Run CheXNet inference on chest X-ray
        Returns: numpy array of 14 pathology probabilities
        """
        # Preprocess image
        input_tensor = self.transform(image).unsqueeze(0)  # Add batch dimension
        input_tensor = input_tensor.to(self.device)
        
        # Run inference
        with torch.no_grad():
            outputs = self.model(input_tensor)
        
        # Convert to numpy
        probabilities = outputs.cpu().numpy()[0]
        
        return probabilities
    
    def scores_to_findings(self, scores, threshold=0.5):
        """
        Convert CheXNet probability scores to clinical findings
        Uses threshold to determine positive findings
        """
        findings = []
        
        for i, prob in enumerate(scores):
            if prob > threshold:
                pathology = self.PATHOLOGIES[i]
                
                # Determine severity based on probability
                if prob > 0.85:
                    severity = 'Critical'
                    confidence = prob
                elif prob > 0.75:
                    severity = 'Severe'
                    confidence = prob
                elif prob > 0.65:
                    severity = 'Moderate'
                    confidence = prob
                else:
                    severity = 'Mild'
                    confidence = prob
                
                # Get clinical interpretation
                interpretation = self.get_clinical_interpretation(pathology)
                
                findings.append({
                    'id': f'{pathology.lower()}_{i}',
                    'type': pathology,
                    'description': f'CheXNet detected {pathology.replace("_", " ")} with {prob*100:.1f}% probability. {interpretation["description"]}',
                    'what_is_it': interpretation['what_is_it'],
                    'normal_appearance': interpretation['normal_appearance'],
                    'clinical_significance': interpretation['clinical_significance'],
                    'confidence': round(float(confidence), 3),
                    'severity': severity,
                    'location': {'probability': float(prob)},
                    'method': 'CheXNet Deep Learning (DenseNet121)'
                })
        
        return findings
    
    def get_clinical_interpretation(self, pathology):
        """Get clinical interpretation for each pathology"""
        interpretations = {
            'Atelectasis': {
                'description': 'Collapse or incomplete expansion of lung tissue.',
                'what_is_it': 'Atelectasis occurs when alveoli (air sacs) deflate or fill with fluid. Common after surgery, with mucus plugging, or from external compression. Can be subsegmental, segmental, or lobar.',
                'normal_appearance': 'Normal lung fields appear uniformly dark (air-filled) with visible bronchovascular markings. No areas of volume loss or increased opacity.',
                'clinical_significance': 'May cause hypoxemia and reduced lung function. Recommend: incentive spirometry, chest physiotherapy, bronchoscopy if persistent, treat underlying cause.'
            },
            'Cardiomegaly': {
                'description': 'Enlarged cardiac silhouette suggesting cardiac disease.',
                'what_is_it': 'Cardiomegaly indicates cardiac enlargement from heart failure, valvular disease, hypertension, or cardiomyopathy. CT ratio >0.50 on PA view is diagnostic.',
                'normal_appearance': 'Normal heart width <50% of chest width on PA view. Clear cardiac borders. Normal cardiothoracic ratio 0.42-0.50.',
                'clinical_significance': 'Suggests underlying cardiac pathology. Recommend: echocardiogram, ECG, BNP levels, cardiology evaluation. Assess for heart failure signs.'
            },
            'Effusion': {
                'description': 'Pleural effusion - fluid in pleural space.',
                'what_is_it': 'Abnormal fluid accumulation between lung and chest wall. Causes: heart failure, pneumonia, malignancy, PE, liver/kidney disease. Appears as blunting of costophrenic angles.',
                'normal_appearance': 'Sharp costophrenic angles bilaterally. No fluid density at lung bases. Hemidiaphragms have crisp borders.',
                'clinical_significance': 'Requires evaluation of underlying cause. Consider: lateral view, ultrasound, thoracentesis if >1cm, Light\'s criteria analysis, treat primary condition.'
            },
            'Infiltration': {
                'description': 'Pulmonary infiltrates indicating air space disease.',
                'what_is_it': 'Infiltrates represent alveolar filling with fluid, cells, or infectious material. Common in pneumonia, edema, hemorrhage, or inflammatory conditions.',
                'normal_appearance': 'Lung parenchyma appears uniformly dark with normal vascular markings. No patchy or confluent opacities.',
                'clinical_significance': 'Active lung pathology requiring workup. Consider: clinical correlation, labs (CBC, cultures), antibiotics if infectious, follow-up imaging to ensure resolution.'
            },
            'Mass': {
                'description': 'Lung mass suggestive of neoplasm.',
                'what_is_it': 'Mass >3cm suggests primary lung cancer, metastasis, or large benign tumor. Requires aggressive investigation. Higher malignancy risk than nodules.',
                'normal_appearance': 'Normal lung parenchyma without discrete mass lesions. Only normal vascular structures visible.',
                'clinical_significance': 'URGENT: High suspicion for malignancy. Immediate CT chest with contrast, PET-CT, tissue diagnosis (biopsy/surgery), oncology/thoracic surgery consultation required.'
            },
            'Nodule': {
                'description': 'Pulmonary nodule detected.',
                'what_is_it': 'Nodule <3cm could be benign granuloma, primary lung cancer, metastasis, hamartoma, or inflammatory. Size and characteristics guide management per Fleischner guidelines.',
                'normal_appearance': 'Lung fields without discrete round/oval opacities. Normal vascular markings only.',
                'clinical_significance': 'Follow Fleischner Society guidelines: <6mm low risk follow-up, 6-8mm serial CT, >8mm consider PET-CT/biopsy. Review smoking history and risk factors.'
            },
            'Pneumonia': {
                'description': 'Pneumonia with consolidation.',
                'what_is_it': 'Acute infection causing alveolar consolidation. Common pathogens: S. pneumoniae, H. influenzae, viruses (COVID-19, influenza), atypicals (Mycoplasma, Legionella).',
                'normal_appearance': 'Clear lung fields bilaterally without consolidation. Normal air-filled appearance.',
                'clinical_significance': 'Requires treatment: antibiotics (consider CAP guidelines), supportive care, follow-up imaging in 6-8 weeks. Assess severity (CURB-65), consider hospitalization criteria.'
            },
            'Pneumothorax': {
                'description': 'Pneumothorax - air in pleural space.',
                'what_is_it': 'Air between lung and chest wall causing collapse. Types: spontaneous, traumatic, iatrogenic, tension (emergency). Visible pleural line with lucency beyond.',
                'normal_appearance': 'Lung markings extend to chest wall periphery. No visible pleural line or excessive lucency.',
                'clinical_significance': 'Size-dependent management: <20% observe with O2, >20% chest tube, tension pneumothorax = immediate decompression. Serial imaging required.'
            },
            'Consolidation': {
                'description': 'Consolidation in lung parenchyma.',
                'what_is_it': 'Air spaces filled with exudate, pus, blood, or cells. Dense opacity on X-ray with air bronchograms. Lobar pneumonia is classic example.',
                'normal_appearance': 'Uniform lung parenchyma without dense opacities. Normal vasculature visible.',
                'clinical_significance': 'Suggests pneumonia or other alveolar process. Workup: clinical context, cultures, antibiotics if infectious, follow-up for resolution.'
            },
            'Edema': {
                'description': 'Pulmonary edema - fluid in lungs.',
                'what_is_it': 'Fluid accumulation in lung interstitium/alveoli. Cardiogenic (heart failure) shows bat-wing pattern, perihilar haziness, Kerley B lines. Non-cardiogenic (ARDS) more diffuse.',
                'normal_appearance': 'Clear lung fields without interstitial thickening, no Kerley lines, no perihilar haziness.',
                'clinical_significance': 'Distinguish cardiogenic vs non-cardiogenic. Cardiogenic: diuretics, treat heart failure. ARDS: supportive ventilation, treat underlying cause. Monitor closely.'
            },
            'Emphysema': {
                'description': 'Emphysema - chronic lung disease.',
                'what_is_it': 'Permanent lung damage with alveolar destruction and hyperinflation. Part of COPD. Shows flattened diaphragms, increased AP diameter, bullae, decreased vascular markings.',
                'normal_appearance': 'Normal lung volume, dome-shaped diaphragms, normal vascular markings throughout.',
                'clinical_significance': 'Chronic condition requiring: smoking cessation, bronchodilators, pulmonary rehabilitation, oxygen if hypoxemic, vaccination, monitor for exacerbations.'
            },
            'Fibrosis': {
                'description': 'Pulmonary fibrosis - lung scarring.',
                'what_is_it': 'Irreversible lung scarring from various causes: idiopathic pulmonary fibrosis (IPF), autoimmune disease, drug toxicity, environmental exposure. Shows reticular opacities, honeycombing.',
                'normal_appearance': 'Normal lung architecture without reticular changes or honeycombing. Clear parenchyma.',
                'clinical_significance': 'Progressive disease. Requires: high-resolution CT, pulmonary function tests, consider antifibrotic therapy, pulmonology referral, assess for transplant candidacy if advanced.'
            },
            'Pleural_Thickening': {
                'description': 'Pleural thickening detected.',
                'what_is_it': 'Thickened pleura from prior infection, asbestos exposure, trauma, or chronic inflammation. May be focal or diffuse. Can cause restrictive lung disease.',
                'normal_appearance': 'Thin, barely visible pleural line. No thickening or calcification.',
                'clinical_significance': 'Usually benign if isolated. Evaluate: occupational history (asbestos), prior TB, trauma. If progressive, consider CT, biopsy to exclude mesothelioma.'
            },
            'Hernia': {
                'description': 'Hiatal hernia detected.',
                'what_is_it': 'Hiatal hernia appears as retrocardiac mass with air-fluid level. Stomach herniates through diaphragmatic hiatus into thorax. Usually asymptomatic, may cause GERD.',
                'normal_appearance': 'Clear retrocardiac space. No masses or air-fluid levels. Normal gastroesophageal junction position.',
                'clinical_significance': 'Usually incidental finding. If symptomatic (GERD, chest pain), consider: upper GI series, endoscopy, PPI therapy, surgical repair if severe.'
            }
        }
        
        return interpretations.get(pathology, {
            'description': f'Detected {pathology}',
            'what_is_it': f'{pathology} identified by deep learning analysis.',
            'normal_appearance': 'Normal chest X-ray appearance.',
            'clinical_significance': 'Clinical correlation recommended.'
        })
    
    def create_annotated_image(self, original_image, findings, scores):
        """Create annotated image with findings overlay"""
        # Convert to RGBA
        if original_image.mode != 'RGBA':
            annotated = original_image.convert('RGBA')
        else:
            annotated = original_image.copy()
        
        # Create overlay
        overlay = Image.new('RGBA', annotated.size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay, 'RGBA')
        
        width, height = annotated.size
        
        # Add header with top findings
        try:
            font_large = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 16)
            font_small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
        except:
            font_large = ImageFont.load_default()
            font_small = ImageFont.load_default()
        
        # Header background
        draw.rectangle([0, 0, width, 40], fill=(0, 0, 0, 200))
        
        # Title
        draw.text((10, 10), "CheXNet Deep Learning Analysis", fill=(255, 255, 255, 255), font=font_large)
        
        # Show top 3 pathology scores
        top_indices = np.argsort(scores)[-3:][::-1]
        y_pos = 50
        
        for idx in top_indices:
            if scores[idx] > 0.3:  # Show if >30% probability
                pathology = self.PATHOLOGIES[idx]
                prob = scores[idx] * 100
                
                # Color based on probability
                if prob > 75:
                    color = (220, 0, 0, 180)  # Red
                elif prob > 60:
                    color = (255, 140, 0, 180)  # Orange
                elif prob > 50:
                    color = (255, 215, 0, 180)  # Gold
                else:
                    color = (100, 149, 237, 180)  # Cornflower blue
                
                # Draw bar
                bar_width = int((prob / 100) * (width - 200))
                draw.rectangle([100, y_pos, 100 + bar_width, y_pos + 20], fill=color)
                
                # Text
                text = f"{pathology}: {prob:.1f}%"
                draw.text((10, y_pos + 3), text, fill=(255, 255, 255, 255), font=font_small)
                
                y_pos += 25
        
        # Composite
        annotated = Image.alpha_composite(annotated, overlay)
        
        return annotated.convert('RGB')
    
    def log_message(self, format, *args):
        """Suppress default logging"""
        pass

if __name__ == '__main__':
    # Initialize model before starting server
    CheXNetHandler.initialize_model()
    
    server = HTTPServer(('0.0.0.0', PORT), CheXNetHandler)
    print(f'🚀 CheXNet Detection Service running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    print(f'🧠 Model: DenseNet121 (CheXNet architecture)')
    print(f'🏥 Pathologies: 14 classes (Atelectasis, Cardiomegaly, Effusion, etc.)')
    print(f'🎯 Deep learning multi-label classification')
    print(f'\n⚠️  Note: Using ImageNet pre-trained weights')
    print(f'💡 For clinical accuracy, load actual CheXNet weights from Stanford\n')
    
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print('\n👋 Server stopped')
        server.server_close()

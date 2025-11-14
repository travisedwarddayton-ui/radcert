#!/usr/bin/env python3
"""
DICOM Converter Service
Converts DICOM files to PNG images for web viewing
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import io
import pydicom
from PIL import Image
import numpy as np

PORT = 8081

class DicomConverterHandler(BaseHTTPRequestHandler):
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Convert DICOM to PNG"""
        try:
            # Read DICOM data
            content_length = int(self.headers['Content-Length'])
            dicom_data = self.rfile.read(content_length)
            
            print(f'📥 Received DICOM data: {len(dicom_data)} bytes')
            
            # Parse DICOM
            dicom = pydicom.dcmread(io.BytesIO(dicom_data))
            
            print(f'✅ DICOM parsed successfully')
            print(f'   Patient: {dicom.get("PatientName", "Unknown")}')
            print(f'   Modality: {dicom.get("Modality", "Unknown")}')
            print(f'   Study Date: {dicom.get("StudyDate", "Unknown")}')
            
            # Extract pixel data
            pixel_array = dicom.pixel_array
            
            print(f'   Image shape: {pixel_array.shape}')
            print(f'   Image dtype: {pixel_array.dtype}')
            
            # Normalize to 0-255 range
            pixel_array = pixel_array.astype(float)
            pixel_min = pixel_array.min()
            pixel_max = pixel_array.max()
            
            if pixel_max > pixel_min:
                pixel_array = ((pixel_array - pixel_min) / (pixel_max - pixel_min) * 255).astype(np.uint8)
            else:
                pixel_array = np.zeros_like(pixel_array, dtype=np.uint8)
            
            # Convert to PIL Image
            if len(pixel_array.shape) == 2:
                # Grayscale image
                image = Image.fromarray(pixel_array, mode='L')
            else:
                # RGB image
                image = Image.fromarray(pixel_array, mode='RGB')
            
            # Convert to PNG
            png_buffer = io.BytesIO()
            image.save(png_buffer, format='PNG')
            png_data = png_buffer.getvalue()
            
            print(f'✅ Converted to PNG: {len(png_data)} bytes')
            
            # Extract metadata
            metadata = {
                'patientName': str(dicom.get('PatientName', '')),
                'patientId': str(dicom.get('PatientID', '')),
                'studyDate': str(dicom.get('StudyDate', '')),
                'modality': str(dicom.get('Modality', '')),
                'studyDescription': str(dicom.get('StudyDescription', '')),
                'seriesDescription': str(dicom.get('SeriesDescription', '')),
                'imageWidth': int(pixel_array.shape[1]),
                'imageHeight': int(pixel_array.shape[0]),
            }
            
            # Send response with both image and metadata
            response = {
                'success': True,
                'imageData': png_data.hex(),  # Send as hex string
                'metadata': metadata
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode())
            
            print(f'✅ Response sent successfully')
            
        except Exception as e:
            print(f'❌ Conversion error: {e}')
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

def run_server():
    """Start the DICOM converter service"""
    server = HTTPServer(('0.0.0.0', PORT), DicomConverterHandler)
    print(f'🚀 DICOM Converter Service running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/')
    server.serve_forever()

if __name__ == '__main__':
    run_server()

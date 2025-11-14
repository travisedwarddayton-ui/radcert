#!/usr/bin/env python3
"""
Upload Proxy Server for DICOM Files
Handles authenticated uploads to GCP Storage from web clients
"""

from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import os
from google.cloud import storage
from google.oauth2 import service_account
import uuid
from datetime import datetime

# Configuration
CREDENTIALS_PATH = "/opt/flutter/firebase-admin-sdk.json"
PORT = 8080

class UploadHandler(BaseHTTPRequestHandler):
    
    def do_OPTIONS(self):
        """Handle CORS preflight requests"""
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'POST, OPTIONS, GET')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Content-Length, X-Filename')
        self.send_header('Access-Control-Max-Age', '86400')
        self.end_headers()
    
    def do_POST(self):
        """Handle file upload"""
        try:
            # Read request body
            content_length = int(self.headers['Content-Length'])
            file_data = self.rfile.read(content_length)
            
            # Get filename from query or generate one
            filename = self.headers.get('X-Filename', 'unknown.dcm')
            
            # Initialize GCP Storage
            credentials = service_account.Credentials.from_service_account_file(
                CREDENTIALS_PATH
            )
            client = storage.Client(credentials=credentials, project='radcert')
            bucket = client.bucket('radcert-dicom-uploads')
            
            # Generate unique filename
            timestamp = int(datetime.now().timestamp() * 1000)
            unique_filename = f'dicom_{timestamp}_{filename}'
            
            # Upload to bucket
            blob = bucket.blob(unique_filename)
            blob.upload_from_string(
                file_data,
                content_type=self.headers.get('Content-Type', 'application/octet-stream')
            )
            
            # Make blob publicly accessible
            blob.make_public()
            
            # Get public URL
            public_url = f'https://storage.googleapis.com/radcert-dicom-uploads/{unique_filename}'
            
            # Send response
            response = {
                'success': True,
                'url': public_url,
                'filename': unique_filename
            }
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode())
            
            print(f'✅ Uploaded: {unique_filename}')
            
        except Exception as e:
            print(f'❌ Upload error: {e}')
            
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
    """Start the upload proxy server"""
    server = HTTPServer(('0.0.0.0', PORT), UploadHandler)
    print(f'🚀 Upload Proxy Server running on port {PORT}')
    print(f'📡 Endpoint: http://localhost:{PORT}/upload')
    print(f'🔐 Using credentials: {CREDENTIALS_PATH}')
    server.serve_forever()

if __name__ == '__main__':
    run_server()

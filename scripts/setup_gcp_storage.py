#!/usr/bin/env python3
"""
GCP Cloud Storage Setup for DICOM Files
Creates a bucket and configures CORS for web uploads
"""

import json
import sys

try:
    from google.cloud import storage
    from google.oauth2 import service_account
    print("✅ google-cloud-storage imported successfully")
except ImportError as e:
    print(f"❌ Failed to import google-cloud-storage: {e}")
    print("📦 INSTALLATION REQUIRED:")
    print("pip install google-cloud-storage==2.10.0")
    exit(1)

# Load service account credentials
CREDENTIALS_PATH = "/opt/flutter/firebase-admin-sdk.json"

def setup_storage_bucket():
    """Create and configure GCP Storage bucket for DICOM files"""
    
    try:
        # Load credentials
        with open(CREDENTIALS_PATH, 'r') as f:
            cred_data = json.load(f)
        
        project_id = cred_data['project_id']
        print(f"📋 Project ID: {project_id}")
        
        # Initialize credentials
        credentials = service_account.Credentials.from_service_account_file(
            CREDENTIALS_PATH
        )
        
        # Initialize storage client
        storage_client = storage.Client(
            credentials=credentials,
            project=project_id
        )
        
        # Bucket name
        bucket_name = f"{project_id}-dicom-uploads"
        print(f"🪣 Bucket name: {bucket_name}")
        
        # Check if bucket exists
        try:
            bucket = storage_client.get_bucket(bucket_name)
            print(f"✅ Bucket '{bucket_name}' already exists")
        except Exception:
            # Create bucket
            print(f"🔨 Creating bucket '{bucket_name}'...")
            bucket = storage_client.create_bucket(bucket_name, location="US")
            print(f"✅ Bucket '{bucket_name}' created successfully")
        
        # Configure CORS for web uploads
        print("🌐 Configuring CORS...")
        cors_configuration = [{
            'origin': ['*'],
            'method': ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
            'responseHeader': ['Content-Type', 'Authorization'],
            'maxAgeSeconds': 3600
        }]
        
        bucket.cors = cors_configuration
        bucket.patch()
        print("✅ CORS configured successfully")
        
        # Make bucket publicly readable (for viewing uploaded images)
        print("🔓 Setting bucket permissions...")
        bucket.make_public(recursive=True, future=True)
        print("✅ Bucket permissions configured")
        
        print("\n" + "="*60)
        print("🎉 GCP Storage Setup Complete!")
        print("="*60)
        print(f"Bucket Name: {bucket_name}")
        print(f"Bucket URL: https://storage.googleapis.com/{bucket_name}/")
        print(f"Project ID: {project_id}")
        print("="*60)
        
        # Save configuration for Flutter app
        config = {
            "project_id": project_id,
            "bucket_name": bucket_name,
            "bucket_url": f"https://storage.googleapis.com/{bucket_name}/",
            "credentials_path": CREDENTIALS_PATH
        }
        
        config_path = "/home/user/flutter_app/assets/gcp_config.json"
        with open(config_path, 'w') as f:
            json.dump(config, f, indent=2)
        print(f"📄 Configuration saved to: {config_path}")
        
        return True
        
    except Exception as e:
        print(f"❌ Error setting up storage: {e}")
        import traceback
        traceback.print_exc()
        return False

if __name__ == "__main__":
    success = setup_storage_bucket()
    sys.exit(0 if success else 1)

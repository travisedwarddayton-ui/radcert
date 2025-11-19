import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../models/dicom_image.dart';
import '../models/measurement.dart';
import '../services/dicom_processing_service.dart';
import '../services/gcp_storage_service.dart';
import '../config/api_config.dart';

class DicomProvider with ChangeNotifier {
  final List<DicomImage> _uploadedImages = [];
  final DicomProcessingService _processingService = DicomProcessingService();
  GCPStorageService? _storageService;
  
  bool _isLoading = false;
  String? _error;
  DicomImage? _selectedImage;

  List<DicomImage> get uploadedImages => List.unmodifiable(_uploadedImages);
  bool get isLoading => _isLoading;
  String? get error => _error;
  DicomImage? get selectedImage => _selectedImage;

  /// Initialize GCP Storage service
  Future<void> initializeGCPStorage() async {
    try {
      // Load GCP configuration from assets
      final configJson = await rootBundle.loadString('assets/gcp_config.json');
      final config = json.decode(configJson);
      
      _storageService = GCPStorageService(
        projectId: config['project_id'] as String,
        bucketName: config['bucket_name'] as String,
      );
      
      if (kDebugMode) {
        debugPrint('✅ GCP Storage initialized');
        debugPrint('📦 Bucket: ${config['bucket_name']}');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to initialize GCP Storage: $e');
      }
      _error = 'Failed to initialize cloud storage: $e';
    }
  }

  /// Upload and process DICOM file
  Future<void> uploadDicomFile({
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (kDebugMode) {
        debugPrint('📤 Starting DICOM upload: $fileName');
      }

      // Process DICOM file
      final dicomImage = await _processingService.processDicomFile(
        fileBytes: fileBytes,
        fileName: fileName,
      );

      if (dicomImage == null) {
        throw Exception('Failed to process DICOM file');
      }

      // Upload to GCP Storage with metadata for organized storage
      if (_storageService != null) {
        final gcpUrl = await _storageService!.uploadDicomFile(
          fileBytes: fileBytes,
          fileName: fileName,
          contentType: 'application/dicom',
          patientName: dicomImage.metadata.patientName,
          modality: dicomImage.metadata.modality,
        );

        if (gcpUrl != null) {
          final updatedImage = dicomImage.copyWith(gcpUrl: gcpUrl);
          _uploadedImages.insert(0, updatedImage);
          _selectedImage = updatedImage;
          
          if (kDebugMode) {
            debugPrint('✅ DICOM file uploaded successfully');
            debugPrint('🔗 GCP URL: $gcpUrl');
          }
        } else {
          // Add image without GCP URL if upload fails
          _uploadedImages.insert(0, dicomImage);
          _selectedImage = dicomImage;
          _error = 'Image processed but cloud upload failed';
        }
      } else {
        // Add image without GCP URL if storage not initialized
        _uploadedImages.insert(0, dicomImage);
        _selectedImage = dicomImage;
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Upload error: $e');
      }
      _error = 'Upload failed: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load existing cases from GCP Storage on app startup
  Future<void> loadExistingCases() async {
    if (kDebugMode) {
      debugPrint('🚀 loadExistingCases() called');
      debugPrint('📡 Storage service initialized: ${_storageService != null}');
    }
    
    if (_storageService == null) {
      if (kDebugMode) {
        debugPrint('⚠️ Storage service not initialized - initializing now...');
      }
      await initializeGCPStorage();
      if (_storageService == null) {
        debugPrint('❌ Failed to initialize storage service');
        return;
      }
    }

    try {
      _isLoading = true;
      notifyListeners();

      if (kDebugMode) {
        debugPrint('📥 Loading existing cases from GCP Storage...');
      }

      final files = await _storageService!.listDicomFiles();

      if (kDebugMode) {
        debugPrint('📦 Found ${files.length} cases to load');
        if (files.isNotEmpty) {
          debugPrint('📝 First file: ${files.first}');
        }
      }

      for (final file in files) {
        // Extract metadata from filename or use provided metadata
        final fileName = file['name'] as String;
        final url = file['url'] as String;
        final created = file['created'] as String;
        final patientName = file['patient_name'] as String? ?? _extractPatientFromPath(fileName);
        final modality = file['modality'] as String? ?? _extractModalityFromPath(fileName);

        // Create placeholder image with metadata only (lazy load full data later)
        final placeholderImage = DicomImage(
          id: fileName,
          fileName: fileName,
          imageBytes: Uint8List(0), // Empty - will be loaded on demand
          uploadedAt: DateTime.parse(created),
          metadata: DicomMetadata(
            patientName: patientName,
            modality: modality,
            studyDate: created.split('T')[0].replaceAll('-', ''),
          ),
          gcpUrl: url,
        );

        _uploadedImages.add(placeholderImage);
      }

      if (kDebugMode) {
        debugPrint('✅ Loaded ${_uploadedImages.length} cases as placeholders');
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to load existing cases: $e');
      }
      _error = 'Failed to load existing cases: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Extract patient name from organized path
  String _extractPatientFromPath(String path) {
    // Path format: {patient_name}/{modality}/{filename}
    final parts = path.split('/');
    if (parts.isNotEmpty) {
      return parts[0].replaceAll('_', ' ');
    }
    return 'Unknown Patient';
  }

  /// Extract modality from organized path
  String _extractModalityFromPath(String path) {
    // Path format: {patient_name}/{modality}/{filename}
    final parts = path.split('/');
    if (parts.length >= 2) {
      return parts[1].toUpperCase();
    }
    return 'CR'; // Default to CR (Computed Radiography)
  }

  /// Load full DICOM data for a case when radiologist selects it (lazy loading)
  Future<void> loadCaseData(DicomImage placeholderImage) async {
    if (placeholderImage.gcpUrl == null || placeholderImage.imageBytes.isNotEmpty) {
      // Already loaded or no URL available
      return;
    }

    try {
      if (kDebugMode) {
        debugPrint('📥 Downloading DICOM data for: ${placeholderImage.fileName}');
      }

      // Extract file path from GCP URL for authenticated proxy download
      // URL format: https://storage.googleapis.com/dicom-eu/PATIENT_NAME/MODALITY/filename.dcm
      final gcpUrl = placeholderImage.gcpUrl!;
      final filePath = gcpUrl.replaceFirst('https://storage.googleapis.com/dicom-eu/', '');
      
      // Use authenticated download proxy instead of direct GCP access (environment-aware)
      final proxyUrl = '${ApiConfig.downloadProxyEndpoint}?file=$filePath';
      
      if (kDebugMode) {
        debugPrint('📡 Downloading via proxy: $proxyUrl');
      }

      // Download DICOM file through authenticated proxy
      final response = await http.get(Uri.parse(proxyUrl)).timeout(
        const Duration(seconds: 30),
      );

      if (response.statusCode == 200) {
        final fileBytes = response.bodyBytes;

        // Process DICOM file
        final dicomImage = await _processingService.processDicomFile(
          fileBytes: fileBytes,
          fileName: placeholderImage.fileName,
        );

        if (dicomImage != null) {
          // Update the placeholder with full DICOM data
          final index = _uploadedImages.indexWhere((img) => img.id == placeholderImage.id);
          if (index != -1) {
            final updatedImage = dicomImage.copyWith(
              gcpUrl: placeholderImage.gcpUrl,
              pathologies: placeholderImage.pathologies,
            );
            _uploadedImages[index] = updatedImage;
            _selectedImage = updatedImage;
            notifyListeners();
            
            if (kDebugMode) {
              debugPrint('✅ Case data loaded successfully');
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to load case data: $e');
      }
      _error = 'Failed to load case data: $e';
      notifyListeners();
    }
  }

  /// Select image for viewing
  void selectImage(DicomImage image) {
    _selectedImage = image;
    notifyListeners();
  }

  /// Add pathology annotation to selected image
  void addPathology(PathologyAnnotation pathology) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedPathologies = [..._selectedImage!.pathologies, pathology];
        final updatedImage = _selectedImage!.copyWith(pathologies: updatedPathologies);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Remove pathology annotation
  void removePathology(String pathologyId) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedPathologies = _selectedImage!.pathologies
            .where((p) => p.id != pathologyId)
            .toList();
        final updatedImage = _selectedImage!.copyWith(pathologies: updatedPathologies);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Add measurement to selected image
  void addMeasurement(Measurement measurement) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedMeasurements = [..._selectedImage!.measurements, measurement];
        final updatedImage = _selectedImage!.copyWith(measurements: updatedMeasurements);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Remove measurement
  void removeMeasurement(String measurementId) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedMeasurements = _selectedImage!.measurements
            .where((m) => m.id != measurementId)
            .toList();
        final updatedImage = _selectedImage!.copyWith(measurements: updatedMeasurements);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Delete image
  Future<void> deleteImage(String imageId) async {
    try {
      final index = _uploadedImages.indexWhere((img) => img.id == imageId);
      if (index != -1) {
        _uploadedImages.removeAt(index);
        if (_selectedImage?.id == imageId) {
          _selectedImage = null;
        }
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Delete error: $e');
      }
    }
  }
}

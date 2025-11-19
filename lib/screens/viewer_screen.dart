import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import '../providers/dicom_provider.dart';
import '../models/dicom_image.dart';
import '../models/measurement.dart';
import '../services/anonymization_service.dart';
import '../services/measurement_service.dart';
import '../widgets/measurement_overlay.dart';
import 'dart:math' as math;
import 'dart:html' as html;

class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  double _brightness = 1.0;
  double _contrast = 1.0;

  bool _isDetecting = false;
  List<Map<String, dynamic>> _camHeatmaps = [];  // Store individual CAM heatmaps
  
  // Measurement tool state
  MeasurementType? _activeMeasurementTool;
  List<MeasurementPoint> _currentMeasurementPoints = [];
  bool _isMeasuring = false;
  final MeasurementService _measurementService = MeasurementService();
  
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();  // For drawer control

  @override
  void initState() {
    super.initState();
    // Check if there's a selected image, if not redirect to home
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<DicomProvider>();
      if (provider.selectedImage == null) {
        Navigator.of(context).pop();
      } else {
        // Load DICOM data if not already loaded
        if (provider.selectedImage!.imageBytes.isEmpty && 
            provider.selectedImage!.gcpUrl != null) {
          if (kDebugMode) {
            debugPrint('📥 Auto-loading DICOM data on viewer init...');
          }
          await provider.loadCaseData(provider.selectedImage!);
        }
        
        // Automatically run detection on load (after data is loaded)
        if (context.mounted && provider.selectedImage!.imageBytes.isNotEmpty) {
          _detectPathologies(context, provider.selectedImage!);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Check screen size for responsive layout
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 900;  // Mobile breakpoint - hide sidebar below 900px
    
    if (kDebugMode) {
      debugPrint('📱 Screen width: ${screenWidth}px, isMobile: $isMobile');
    }
    
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text('RadCert Radiology Workstation'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        leading: isMobile
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  Navigator.of(context).pop();
                },
                tooltip: 'Back to Home',
              )
            : null,
        actions: [
          // Hamburger menu for mobile to access patient cases drawer
          if (isMobile)
            IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () {
                _scaffoldKey.currentState?.openDrawer();
              },
              tooltip: 'Patient Cases',
            ),
          IconButton(
            icon: const Icon(Icons.straighten),
            onPressed: () => _showMeasurementToolbar(context),
            tooltip: 'Measurement Tools',
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showMetadataDialog(context),
            tooltip: 'View Metadata',
          ),
          IconButton(
            icon: const Icon(Icons.privacy_tip),
            onPressed: () => _anonymizeDicom(context),
            tooltip: 'Anonymize & Download',
          ),
        ],
      ),
      body: Consumer<DicomProvider>(
        builder: (context, provider, child) {
          final image = provider.selectedImage;
          
          if (image == null) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.arrow_back, size: 48, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('No image selected'),
                  SizedBox(height: 8),
                  Text('Returning to home...', style: TextStyle(color: Colors.grey)),
                ],
              ),
            );
          }

          // 3-Column Radiology Workstation Layout
          return Row(
            children: [
              // LEFT SIDEBAR - Case Studies List (Desktop only)
              if (!isMobile)
                _buildCaseStudiesSidebar(context, provider),
              
              // CENTER - DICOM Viewer (takes all remaining space)
              Expanded(
                child: Column(
                  children: [
                    // Image Controls - Compact toolbar
                    Container(
                      color: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.brightness_6, size: 16, color: Colors.grey),
                          Expanded(
                            child: Slider(
                              value: _brightness,
                              min: 0.5,
                              max: 2.0,
                              onChanged: (value) {
                                setState(() {
                                  _brightness = value;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.contrast, size: 16, color: Colors.grey),
                          Expanded(
                            child: Slider(
                              value: _contrast,
                              min: 0.5,
                              max: 2.0,
                              onChanged: (value) {
                                setState(() {
                                  _contrast = value;
                                });
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () {
                              setState(() {
                                _brightness = 1.0;
                                _contrast = 1.0;
                              });
                            },
                            tooltip: 'Reset',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                    ),
                    
                    // Image Display
                    Expanded(
                      child: Container(
                        color: Colors.black,
                        child: Center(
                          child: image.imageBytes.isEmpty
                              ? const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircularProgressIndicator(
                                      color: Colors.white,
                                    ),
                                    SizedBox(height: 16),
                                    Text(
                                      'Loading image data...',
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                  ],
                                )
                              : Stack(
                                  children: [
                                    // Main image with brightness/contrast and pinch-to-zoom
                                    InteractiveViewer(
                                      minScale: 0.5,
                                      maxScale: 4.0,
                                      panEnabled: !_isMeasuring,
                                      scaleEnabled: !_isMeasuring,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          ColorFiltered(
                                            colorFilter: ColorFilter.matrix(
                                              _getColorMatrix(),
                                            ),
                                            child: Image.memory(
                                              image.imageBytes,
                                              fit: BoxFit.contain,
                                              errorBuilder: (context, error, stackTrace) {
                                                return const Center(
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Icon(
                                                        Icons.broken_image,
                                                        size: 64,
                                                        color: Colors.grey,
                                                      ),
                                                      SizedBox(height: 16),
                                                      Text(
                                                        'Unable to display image',
                                                        style: TextStyle(color: Colors.grey),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          // Measurement overlay
                                          if (image.measurements.isNotEmpty || _isMeasuring)
                                            MeasurementOverlay(
                                              imageSize: Size(
                                                image.metadata.imageWidth?.toDouble() ?? 512,
                                                image.metadata.imageHeight?.toDouble() ?? 512,
                                              ),
                                              measurements: image.measurements,
                                              activeTool: _activeMeasurementTool,
                                              currentPoints: _currentMeasurementPoints,
                                              onTap: _handleMeasurementTap,
                                            ),
                                        ],
                                      ),
                                    ),
                                    // CAM viewer button
                                    if (_camHeatmaps.isNotEmpty && !_isDetecting)
                                      Positioned(
                                        top: 16,
                                        right: 16,
                                        child: ElevatedButton.icon(
                                          onPressed: () => _showCAMViewer(context),
                                          icon: const Icon(Icons.grid_view, size: 16),
                                          label: Text('View ${_camHeatmaps.length} Heatmaps'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.orange,
                                            foregroundColor: Colors.white,
                                          ),
                                        ),
                                      ),
                                    // Measurement toolbar (when measuring)
                                    if (_isMeasuring)
                                      Positioned(
                                        bottom: 16,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                          child: Card(
                                            color: Measurement.getTypeColor(_activeMeasurementTool!),
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    '${Measurement.getTypeIcon(_activeMeasurementTool!)} ${Measurement.getTypeName(_activeMeasurementTool!)}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Text(
                                                    '${_currentMeasurementPoints.length} point${_currentMeasurementPoints.length != 1 ? 's' : ''}',
                                                    style: const TextStyle(color: Colors.white70),
                                                  ),
                                                  const SizedBox(width: 16),
                                                  if (_canCompleteMeasurement())
                                                    ElevatedButton.icon(
                                                      onPressed: _completeMeasurement,
                                                      icon: const Icon(Icons.check, size: 18),
                                                      label: const Text('Complete'),
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor: Colors.green,
                                                        foregroundColor: Colors.white,
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 8,
                                                        ),
                                                      ),
                                                    ),
                                                  const SizedBox(width: 8),
                                                  ElevatedButton.icon(
                                                    onPressed: _cancelMeasurement,
                                                    icon: const Icon(Icons.close, size: 18),
                                                    label: const Text('Cancel'),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.red,
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 12,
                                                        vertical: 8,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              // RIGHT SIDEBAR - AI Anomalies (Desktop only)
              if (!isMobile)
                _buildAnomaliesSidebar(context, provider, image),
            ],
          );
        },
      ),
      // MOBILE DRAWER - Case Studies List
      drawer: isMobile
          ? Consumer<DicomProvider>(
              builder: (context, provider, child) {
                return Drawer(
                  child: _buildCaseStudiesSidebar(context, provider),
                );
              },
            )
          : null,
      // MOBILE FAB - AI Findings
      floatingActionButton: isMobile
          ? Consumer<DicomProvider>(
              builder: (context, provider, child) {
                final image = provider.selectedImage;
                if (image == null) return const SizedBox.shrink();
                
                final findingsCount = image.pathologies.length;
                return FloatingActionButton.extended(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) => DraggableScrollableSheet(
                        initialChildSize: 0.7,
                        minChildSize: 0.3,
                        maxChildSize: 0.95,
                        expand: false,
                        builder: (context, scrollController) {
                          return _buildAnomaliesSidebar(context, provider, image);
                        },
                      ),
                    );
                  },
                  icon: Icon(
                    findingsCount > 0 ? Icons.warning_amber_rounded : Icons.analytics,
                    color: Colors.white,
                  ),
                  label: Text(
                    findingsCount > 0 ? '$findingsCount Finding${findingsCount != 1 ? 's' : ''}' : 'AI',
                    style: const TextStyle(color: Colors.white),
                  ),
                  backgroundColor: findingsCount > 0 ? Colors.red : Colors.blue,
                );
              },
            )
          : null,
    );
  }

  List<double> _getColorMatrix() {
    // Brightness and contrast adjustment matrix
    final brightness = (_brightness - 1.0) * 255;
    final contrast = _contrast;
    final offset = 128 * (1 - contrast) + brightness;

    return [
      contrast, 0, 0, 0, offset,
      0, contrast, 0, 0, offset,
      0, 0, contrast, 0, offset,
      0, 0, 0, 1, 0,
    ];
  }

  Future<void> _detectPathologies(BuildContext context, DicomImage image) async {
    if (_isDetecting) return; // Prevent multiple concurrent detections
    
    // Intelligent AI Service Routing based on modality
    final modality = image.metadata.modality?.toUpperCase();
    final bodyPart = image.metadata.bodyPart?.toUpperCase();
    
    // Check if this is a chest X-ray
    final isChestXray = modality == 'CR' || modality == 'DX' || modality == 'CXR';
    final isChestBodyPart = bodyPart != null && (bodyPart.contains('CHEST') || bodyPart.contains('THORAX'));
    final isChest = isChestXray || isChestBodyPart;
    
    // Select appropriate AI service endpoint
    String aiEndpoint;
    String aiServiceName;
    
    if (isChest) {
      // CHEST X-RAYS → Medical-Grade TorchXRayVision AI (port 8083)
      aiEndpoint = 'https://8083-igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';
      aiServiceName = 'TorchXRayVision (Medical-Grade Chest AI)';
    } else {
      // NON-CHEST IMAGES → Multi-Purpose AI Ensemble (port 8084)
      aiEndpoint = 'https://8084-igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';
      aiServiceName = 'Multi-Purpose AI Ensemble';
    }
    
    setState(() {
      _isDetecting = true;
    });

    try {
      // Show which AI service is being used
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Analyzing with $aiServiceName...\nModality: ${modality ?? "Unknown"}, Body Part: ${bodyPart ?? "Unknown"}'),
            backgroundColor: Colors.blue,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      
      // Call appropriate AI detection service
      final response = await http.post(
        Uri.parse(aiEndpoint),
        headers: {'Content-Type': 'application/octet-stream'},
        body: image.imageBytes,
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        // New format from ensemble CAM service
        final findings = responseData['findings'] as List;
        
        // Note: We don't use the annotated_image from backend
        // Findings are displayed in the right sidebar only, not overlaid on the image
        
        // Get individual CAM heatmaps for scrollable viewing
        if (responseData.containsKey('cam_heatmaps')) {
          final camList = responseData['cam_heatmaps'] as List;
          setState(() {
            _camHeatmaps = camList.map((cam) => {
              'pathology': cam['pathology'] as String,
              'confidence': (cam['confidence'] as num).toDouble(),
              'image': base64.decode(cam['image'] as String),
            }).toList();
          });
        }
        
        // Add pathologies from ensemble findings
        for (final finding in findings) {
          // Determine severity based on confidence
          String severity;
          final confidence = (finding['confidence'] as num).toDouble();
          if (confidence >= 0.8) {
            severity = 'high';
          } else if (confidence >= 0.6) {
            severity = 'moderate';
          } else {
            severity = 'low';
          }
          
          final pathology = PathologyAnnotation(
            id: finding['id'] as String,
            type: finding['type'] as String,
            description: finding['description'] as String,
            confidence: confidence,
            severity: severity,
          );
          
          if (context.mounted) {
            context.read<DicomProvider>().addPathology(pathology);
          }
        }

        if (context.mounted) {
          if (findings.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✓ AI detected ${findings.length} findings - Check sidebar for details'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 4),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('No anomalies detected'),
                backgroundColor: Colors.blue,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Detection error: $e');
      }
      
      // Show error to user
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Detection failed: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () {
                _detectPathologies(context, context.read<DicomProvider>().selectedImage!);
              },
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDetecting = false;
        });
      }
    }
  }

  void _addManualAnnotation(BuildContext context) {
    final typeController = TextEditingController();
    final descriptionController = TextEditingController();
    String severity = 'Mild';

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Manual Annotation'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: typeController,
                decoration: const InputDecoration(
                  labelText: 'Finding Type',
                  hintText: 'e.g., Nodule, Opacity, Mass',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Detailed description of the finding',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: severity,
                decoration: const InputDecoration(
                  labelText: 'Severity',
                ),
                items: ['Mild', 'Moderate', 'Severe', 'Critical']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    severity = value;
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (typeController.text.isNotEmpty &&
                  descriptionController.text.isNotEmpty) {
                final pathology = PathologyAnnotation(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  type: typeController.text,
                  description: descriptionController.text,
                  severity: severity,
                );
                
                context.read<DicomProvider>().addPathology(pathology);
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showMetadataDialog(BuildContext context) {
    final provider = context.read<DicomProvider>();
    final image = provider.selectedImage;
    
    if (image == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('DICOM Metadata'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _MetadataRow('File Name', image.fileName),
              _MetadataRow('Upload Date', _formatDateTime(image.uploadedAt)),
              if (image.gcpUrl != null)
                _MetadataRow('Storage URL', image.gcpUrl!, maxLines: 2),
              const Divider(height: 24),
              const Text(
                'Medical Information',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              if (image.metadata.patientName != null)
                _MetadataRow('Patient Name', image.metadata.patientName!),
              if (image.metadata.patientId != null)
                _MetadataRow('Patient ID', image.metadata.patientId!),
              if (image.metadata.studyDate != null)
                _MetadataRow('Study Date', image.metadata.studyDate!),
              if (image.metadata.modality != null)
                _MetadataRow('Modality', image.metadata.modality!),
              if (image.metadata.bodyPart != null)
                _MetadataRow('Body Part', image.metadata.bodyPart!),
              if (image.metadata.studyDescription != null)
                _MetadataRow('Study Description', image.metadata.studyDescription!),
              if (image.metadata.imageWidth != null)
                _MetadataRow('Image Size', 
                  '${image.metadata.imageWidth} x ${image.metadata.imageHeight}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _anonymizeDicom(BuildContext context) async {
    final provider = context.read<DicomProvider>();
    final image = provider.selectedImage;
    
    if (image == null || image.gcpUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ No DICOM file available to anonymize'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.privacy_tip, color: Colors.orange),
            SizedBox(width: 12),
            Text('Anonymize DICOM'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This will create an anonymized version of the DICOM file:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text('✓ Detect and black out patient name on image'),
            const Text('✓ Strip sensitive metadata (name, DOB, ID, etc.)'),
            const Text('✓ Save anonymized version to GCP'),
            const Text('✓ Download anonymized file'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: const Text(
                '⚠️ This process may take 10-30 seconds for OCR text detection.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.privacy_tip),
            label: const Text('Anonymize'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    // Show progress dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Anonymizing DICOM file...'),
            SizedBox(height: 8),
            Text(
              'Detecting and redacting patient information',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );

    try {
      // Call anonymization service
      final anonymizationService = AnonymizationService();
      final result = await anonymizationService.anonymizeDicom(
        dicomUrl: image.gcpUrl!,
      );

      if (!context.mounted) return;
      Navigator.pop(context); // Close progress dialog

      if (result == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Anonymization failed'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Show success and download option
      final download = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 12),
              Text('Anonymization Complete!'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '✅ Found and redacted ${result['text_regions_found']} text regions',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if ((result['text_detected'] as List).isNotEmpty)
                Text(
                  'Detected text: ${(result['text_detected'] as List).join(", ")}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              const SizedBox(height: 16),
              const Text('The anonymized file has been saved to GCP:'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  result['anonymized_path'],
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
              const SizedBox(height: 16),
              Image.memory(
                result['preview_image'],
                height: 200,
                fit: BoxFit.contain,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.download),
              label: const Text('Download Anonymized DICOM'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );

      if (download == true && context.mounted) {
        // Download the anonymized file
        await _downloadAnonymizedFile(context, result['anonymized_url']);
      }

    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Close progress dialog if still open
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _downloadAnonymizedFile(BuildContext context, String anonymizedUrl) async {
    try {
      // Show downloading progress
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
                SizedBox(width: 16),
                Text('Downloading anonymized DICOM...'),
              ],
            ),
            duration: Duration(seconds: 30),
          ),
        );
      }

      final anonymizationService = AnonymizationService();
      final fileBytes = await anonymizationService.downloadAnonymizedDicom(anonymizedUrl);

      if (fileBytes == null) {
        throw Exception('Download failed');
      }

      // Trigger browser download
      final blob = html.Blob([fileBytes]);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', 'anonymized_dicom.dcm')
        ..click();
      html.Url.revokeObjectUrl(url);

      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 16),
                Text('✅ Anonymized DICOM downloaded successfully'),
              ],
            ),
            backgroundColor: Colors.green,
          ),
        );
      }

    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Download failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showCAMViewer(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Container(
          width: MediaQuery.of(context).size.width * 0.8,
          height: MediaQuery.of(context).size.height * 0.9,
          child: Column(
            children: [
              // Header
              Container(
                color: Colors.orange.shade700,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.heat_pump, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Class Activation Maps (CAM)',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${_camHeatmaps.length} Heatmaps - Click any finding to view individually',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Scrollable heatmap list
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _camHeatmaps.length,
                  itemBuilder: (context, index) {
                    final cam = _camHeatmaps[index];
                    return InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _showIndividualCAM(context, cam, index);
                      },
                      child: Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        elevation: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header
                            Container(
                              color: Colors.grey.shade200,
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'Finding #${index + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      cam['pathology'] as String,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade100,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${((cam['confidence'] as double) * 100).toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.touch_app, color: Colors.grey),
                                ],
                              ),
                            ),
                            // CAM heatmap image
                            Image.memory(
                              cam['image'] as Uint8List,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  height: 300,
                                  color: Colors.grey.shade300,
                                  child: const Center(
                                    child: Icon(Icons.broken_image, size: 48),
                                  ),
                                );
                              },
                            ),
                            // Legend
                            Container(
                              color: Colors.grey.shade100,
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [Colors.red, Colors.yellow, Colors.blue],
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Red/Yellow = High attention | Blue = Low attention | Tap to view full screen',
                                      style: TextStyle(fontSize: 12, color: Colors.black87),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showIndividualCAM(BuildContext context, Map<String, dynamic> cam, int index) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          height: MediaQuery.of(context).size.height * 0.9,
          child: Column(
            children: [
              // Header
              Container(
                color: Colors.orange.shade700,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Finding #${index + 1}',
                        style: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cam['pathology'] as String,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Confidence: ${((cam['confidence'] as double) * 100).toStringAsFixed(1)}%',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Full-size CAM heatmap
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.memory(
                      cam['image'] as Uint8List,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey.shade800,
                          child: const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.broken_image, size: 64, color: Colors.white54),
                                SizedBox(height: 16),
                                Text(
                                  'Unable to load heatmap',
                                  style: TextStyle(color: Colors.white54),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              // Legend and controls
              Container(
                color: Colors.grey.shade900,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.red, Colors.yellow, Colors.blue],
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Red/Yellow = High AI attention (pathology detected here) | Blue = Low attention (normal tissue)',
                            style: TextStyle(fontSize: 13, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        Icon(Icons.zoom_in, color: Colors.white70, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Pinch to zoom • Pan to explore',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// LEFT SIDEBAR - Case Studies List
  Widget _buildCaseStudiesSidebar(BuildContext context, DicomProvider provider) {
    final selectedImage = provider.selectedImage;
    
    // Filter images by current patient only
    final patientImages = selectedImage != null
        ? provider.uploadedImages.where((img) => 
            img.metadata.patientName == selectedImage.metadata.patientName
          ).toList()
        : provider.uploadedImages;
    
    if (kDebugMode) {
      debugPrint('🔍 Filtering images for patient: ${selectedImage?.metadata.patientName}');
      debugPrint('📊 Total images: ${provider.uploadedImages.length}, Filtered images: ${patientImages.length}');
    }
    
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 900;
    
    return Container(
      width: isMobile ? null : 280,  // Full width on mobile, fixed 280px on desktop
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border(
          right: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade300),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.folder_open,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Patient Cases',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),

          // Case Count
          if (patientImages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${patientImages.length} image${patientImages.length != 1 ? 's' : ''} for this patient',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  if (selectedImage != null)
                    Text(
                      selectedImage.metadata.patientName ?? 'Unknown Patient',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                ],
              ),
            ),

          // Case List
          Expanded(
            child: patientImages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.medical_services_outlined,
                            size: 48,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No cases loaded',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Upload DICOM files to begin',
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 11,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: patientImages.length,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemBuilder: (context, index) {
                      final caseImage = patientImages[index];
                      final isSelected = provider.selectedImage?.id == caseImage.id;

                      return InkWell(
                        onTap: () async {
                          provider.selectImage(caseImage);
                          
                          // Load full DICOM data if not already loaded (lazy loading)
                          if (caseImage.imageBytes.isEmpty && caseImage.gcpUrl != null) {
                            // Show loading indicator
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Loading image...'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                            
                            // Wait for data to load
                            await provider.loadCaseData(caseImage);
                            
                            // Only analyze after image is loaded and if we have valid data
                            if (context.mounted && 
                                provider.selectedImage != null && 
                                provider.selectedImage!.imageBytes.isNotEmpty) {
                              _detectPathologies(context, provider.selectedImage!);
                            }
                          } else {
                            // Image already loaded, analyze immediately
                            if (context.mounted) {
                              _detectPathologies(context, caseImage);
                            }
                          }
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey.shade300,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Patient Name
                              Row(
                                children: [
                                  Icon(
                                    Icons.person,
                                    size: 16,
                                    color: isSelected
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.grey.shade700,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      caseImage.metadata.patientName ?? 'Unknown Patient',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: isSelected
                                            ? Theme.of(context).colorScheme.primary
                                            : Colors.black87,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Modality
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.shade100,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      caseImage.metadata.modality ?? 'N/A',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blue.shade900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      caseImage.metadata.bodyPart ?? 'Unknown',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),

                              // Study Date
                              if (caseImage.metadata.studyDate != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.calendar_today,
                                      size: 11,
                                      color: Colors.grey.shade600,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      caseImage.metadata.studyDate!,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],

                              // Pathology Badge
                              if (caseImage.pathologies.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.warning_amber_rounded,
                                        size: 12,
                                        color: Colors.red.shade900,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${caseImage.pathologies.length} finding${caseImage.pathologies.length != 1 ? 's' : ''}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.red.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// RIGHT SIDEBAR - AI Anomalies
  Widget _buildAnomaliesSidebar(BuildContext context, DicomProvider provider, DicomImage image) {
    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border(
          left: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _isDetecting
                  ? Colors.orange.shade100
                  : image.pathologies.isEmpty
                      ? Colors.grey.shade200
                      : Colors.red.shade100,
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade300),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _isDetecting ? Icons.psychology : Icons.analytics,
                      color: _isDetecting
                          ? Colors.orange.shade900
                          : image.pathologies.isEmpty
                              ? Colors.grey.shade700
                              : Colors.red.shade900,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI Anomaly Detection',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: _isDetecting
                            ? Colors.orange.shade900
                            : image.pathologies.isEmpty
                                ? Colors.grey.shade900
                                : Colors.red.shade900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _isDetecting
                            ? Colors.orange.shade200
                            : image.pathologies.isEmpty
                                ? Colors.grey.shade300
                                : Colors.red.shade200,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _isDetecting
                            ? 'Analyzing...'
                            : image.pathologies.isEmpty
                                ? 'No Anomalies'
                                : '${image.pathologies.length} Finding${image.pathologies.length != 1 ? 's' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _isDetecting
                              ? Colors.orange.shade900
                              : image.pathologies.isEmpty
                                  ? Colors.grey.shade700
                                  : Colors.red.shade900,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (!_isDetecting)
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 18),
                        onPressed: () => _detectPathologies(context, image),
                        tooltip: 'Re-run Detection',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Findings List
          Expanded(
            child: _isDetecting
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'Medical-grade AI analyzing...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.orange.shade900,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'This may take 30-45 seconds',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : image.pathologies.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 48,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No anomalies detected',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'The AI analysis found no significant pathologies',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: image.pathologies.length,
                        padding: const EdgeInsets.all(12),
                        itemBuilder: (context, index) {
                          final pathology = image.pathologies[index];
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Material(
                              borderRadius: BorderRadius.circular(8),
                              elevation: 2,
                              child: InkWell(
                                onTap: () {
                                  // Show individual CAM heatmap when clicking on finding
                                  if (_camHeatmaps.isNotEmpty && index < _camHeatmaps.length) {
                                    _showIndividualCAM(context, _camHeatmaps[index], index);
                                  }
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _getSeverityColor(pathology.severity),
                                      width: 2,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Header Row
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _getSeverityColor(pathology.severity).withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              pathology.severity.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: _getSeverityColor(pathology.severity),
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          IconButton(
                                            icon: const Icon(Icons.delete, size: 16),
                                            onPressed: () {
                                              provider.removePathology(pathology.id);
                                            },
                                            color: Colors.red.shade400,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),

                                      // Pathology Type
                                      Text(
                                        pathology.type,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 6),

                                      // Description
                                      Text(
                                        pathology.description,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),

                                      // Confidence
                                      if (pathology.confidence != null) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: LinearProgressIndicator(
                                                value: pathology.confidence!,
                                                backgroundColor: Colors.grey.shade200,
                                                valueColor: AlwaysStoppedAnimation(
                                                  _getSeverityColor(pathology.severity),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${(pathology.confidence! * 100).toStringAsFixed(1)}%',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: _getSeverityColor(pathology.severity),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],

                                      // Tap hint
                                      if (_camHeatmaps.isNotEmpty && index < _camHeatmaps.length) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.touch_app,
                                              size: 14,
                                              color: Colors.grey.shade600,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Tap to view CAM heatmap',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.grey.shade600,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),

          // Footer - CAM Heatmap Button
          if (_camHeatmaps.isNotEmpty && !_isDetecting)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                border: Border(
                  top: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _showCAMViewer(context),
                  icon: const Icon(Icons.grid_view, size: 18),
                  label: Text('View All ${_camHeatmaps.length} Heatmaps'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Show measurement toolbar dialog
  void _showMeasurementToolbar(BuildContext context) {
    final provider = context.read<DicomProvider>();
    final image = provider.selectedImage;
    
    if (image == null) return;
    
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              children: [
                Icon(Icons.straighten, size: 24),
                SizedBox(width: 12),
                Text(
                  'Measurement Tools',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 2.5,
              children: [
                _buildMeasurementToolButton(
                  context,
                  type: MeasurementType.distance,
                  icon: Icons.straighten,
                  label: 'Distance',
                  description: 'Measure length',
                ),
                _buildMeasurementToolButton(
                  context,
                  type: MeasurementType.circle,
                  icon: Icons.circle_outlined,
                  label: 'Circle',
                  description: 'Measure nodule',
                ),
                _buildMeasurementToolButton(
                  context,
                  type: MeasurementType.area,
                  icon: Icons.crop_square,
                  label: 'Area',
                  description: 'Measure region',
                ),
                _buildMeasurementToolButton(
                  context,
                  type: MeasurementType.angle,
                  icon: Icons.architecture,
                  label: 'Angle',
                  description: 'Measure angle',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (image.measurements.isNotEmpty) ...[
              const Divider(),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${image.measurements.length} measurement${image.measurements.length != 1 ? 's' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _showMeasurementsList(context);
                    },
                    icon: const Icon(Icons.list),
                    label: const Text('View All'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
  
  Widget _buildMeasurementToolButton(
    BuildContext context, {
    required MeasurementType type,
    required IconData icon,
    required String label,
    required String description,
  }) {
    final color = Measurement.getTypeColor(type);
    
    return ElevatedButton(
      onPressed: () {
        Navigator.pop(context);
        _startMeasurement(type);
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.1),
        foregroundColor: color,
        padding: const EdgeInsets.all(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 28),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          Text(
            description,
            style: const TextStyle(fontSize: 10),
          ),
        ],
      ),
    );
  }

  /// Start measurement process
  void _startMeasurement(MeasurementType type) {
    setState(() {
      _activeMeasurementTool = type;
      _currentMeasurementPoints = [];
      _isMeasuring = true;
    });
    
    // Show instructions
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(MeasurementService.getInstructions(type, 0)),
        backgroundColor: Measurement.getTypeColor(type),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// Handle tap on image during measurement
  void _handleMeasurementTap(Offset position) {
    if (!_isMeasuring || _activeMeasurementTool == null) return;
    
    setState(() {
      _currentMeasurementPoints.add(MeasurementPoint(x: position.dx, y: position.dy));
    });
    
    // Show updated instructions
    final instructions = MeasurementService.getInstructions(
      _activeMeasurementTool!,
      _currentMeasurementPoints.length,
    );
    
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(instructions),
        backgroundColor: Measurement.getTypeColor(_activeMeasurementTool!),
        duration: const Duration(seconds: 2),
        action: _canCompleteMeasurement()
            ? SnackBarAction(
                label: 'Complete',
                textColor: Colors.white,
                onPressed: _completeMeasurement,
              )
            : null,
      ),
    );
    
    // Auto-complete for measurements with fixed point count
    if (_shouldAutoComplete()) {
      Future.delayed(const Duration(milliseconds: 500), _completeMeasurement);
    }
  }

  bool _canCompleteMeasurement() {
    if (_activeMeasurementTool == null) return false;
    
    switch (_activeMeasurementTool!) {
      case MeasurementType.distance:
      case MeasurementType.circle:
        return _currentMeasurementPoints.length >= 2;
      case MeasurementType.area:
      case MeasurementType.angle:
        return _currentMeasurementPoints.length >= 3;
    }
  }

  bool _shouldAutoComplete() {
    if (_activeMeasurementTool == null) return false;
    
    switch (_activeMeasurementTool!) {
      case MeasurementType.distance:
      case MeasurementType.circle:
        return _currentMeasurementPoints.length >= 2;
      case MeasurementType.angle:
        return _currentMeasurementPoints.length >= 3;
      case MeasurementType.area:
        return false; // Area can have any number of points >= 3
    }
  }

  /// Complete current measurement
  Future<void> _completeMeasurement() async {
    if (!_canCompleteMeasurement() || _activeMeasurementTool == null) return;
    
    final provider = context.read<DicomProvider>();
    final image = provider.selectedImage;
    
    if (image == null || image.gcpUrl == null) return;
    
    // Show calculating indicator
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            SizedBox(width: 16),
            Text('Calculating measurement...'),
          ],
        ),
        backgroundColor: Measurement.getTypeColor(_activeMeasurementTool!),
        duration: const Duration(seconds: 30),
      ),
    );
    
    try {
      // Call measurement service
      final measurement = await _measurementService.calculateMeasurement(
        type: _activeMeasurementTool!,
        points: _currentMeasurementPoints,
        dicomUrl: image.gcpUrl!,
      );
      
      if (measurement != null && mounted) {
        // Add measurement to image
        provider.addMeasurement(measurement);
        
        // Clear measuring state
        setState(() {
          _activeMeasurementTool = null;
          _currentMeasurementPoints = [];
          _isMeasuring = false;
        });
        
        // Show success
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Measurement complete: ${measurement.label}'),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'View',
              textColor: Colors.white,
              onPressed: () => _showMeasurementsList(context),
            ),
          ),
        );
      } else {
        throw Exception('Measurement calculation failed');
      }
      
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Measurement error: $e');
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Measurement failed: $e'),
            backgroundColor: Colors.red,
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: _completeMeasurement,
            ),
          ),
        );
      }
    }
  }

  /// Cancel current measurement
  void _cancelMeasurement() {
    setState(() {
      _activeMeasurementTool = null;
      _currentMeasurementPoints = [];
      _isMeasuring = false;
    });
    
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Measurement cancelled'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /// Show list of all measurements
  void _showMeasurementsList(BuildContext context) {
    final provider = context.read<DicomProvider>();
    final image = provider.selectedImage;
    
    if (image == null) return;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.straighten),
            SizedBox(width: 12),
            Text('Measurements'),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: image.measurements.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No measurements yet'),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: image.measurements.length,
                  itemBuilder: (context, index) {
                    final measurement = image.measurements[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Measurement.getTypeColor(measurement.type),
                          child: Text(
                            Measurement.getTypeIcon(measurement.type),
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                        title: Text(
                          Measurement.getTypeName(measurement.type),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              measurement.label,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (measurement.pixelSpacing != null)
                              Text(
                                'Pixel spacing: ${measurement.pixelSpacing!.toStringAsFixed(3)} mm/px',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete),
                          onPressed: () {
                            provider.removeMeasurement(measurement.id);
                            Navigator.pop(context);
                            if (image.measurements.length > 1) {
                              _showMeasurementsList(context);
                            }
                          },
                          color: Colors.red,
                        ),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'mild':
        return Colors.green;
      case 'moderate':
        return Colors.orange;
      case 'severe':
        return Colors.red;
      case 'critical':
        return Colors.red.shade900;
      default:
        return Colors.grey;
    }
  }
}

class _MetadataRow extends StatelessWidget {
  final String label;
  final String value;
  final int maxLines;

  const _MetadataRow(this.label, this.value, {this.maxLines = 1});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _PathologyCard extends StatelessWidget {
  final PathologyAnnotation pathology;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const _PathologyCard({
    required this.pathology,
    required this.onDelete,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.medical_information,
                  color: _getSeverityColor(pathology.severity),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pathology.type,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(pathology.severity).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    pathology.severity,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _getSeverityColor(pathology.severity),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, size: 18),
                  onPressed: onDelete,
                  color: Colors.red.shade400,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              pathology.description,
              style: const TextStyle(fontSize: 13),
            ),
            if (pathology.confidence != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text(
                    'Confidence: ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${(pathology.confidence! * 100).toStringAsFixed(1)}%',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.touch_app, size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    'Tap to view CAM heatmap',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ));
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'mild':
        return Colors.green;
      case 'moderate':
        return Colors.orange;
      case 'severe':
        return Colors.red;
      case 'critical':
        return Colors.red.shade900;
      default:
        return Colors.grey;
    }
  }

}

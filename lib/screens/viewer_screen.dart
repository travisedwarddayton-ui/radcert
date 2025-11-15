import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import '../providers/dicom_provider.dart';
import '../models/dicom_image.dart';
import 'dart:math' as math;

class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  double _brightness = 1.0;
  double _contrast = 1.0;
  bool _showAnnotations = true;

  Uint8List? _annotatedImageBytes;
  bool _isDetecting = false;
  List<Map<String, dynamic>> _camHeatmaps = [];  // Store individual CAM heatmaps

  @override
  void initState() {
    super.initState();
    // Check if there's a selected image, if not redirect to home
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<DicomProvider>();
      if (provider.selectedImage == null) {
        Navigator.of(context).pop();
      } else {
        // Automatically run detection on load
        _detectPathologies(context, provider.selectedImage!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('DICOM Viewer'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        actions: [
          IconButton(
            icon: Icon(_showAnnotations ? Icons.visibility : Icons.visibility_off),
            onPressed: () {
              setState(() {
                _showAnnotations = !_showAnnotations;
              });
            },
            tooltip: 'Toggle Annotations',
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showMetadataDialog(context),
            tooltip: 'View Metadata',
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

          return Row(
            children: [
              // Main Viewer Area
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    // Image Controls
                    Container(
                      color: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Text('Brightness:'),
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
                          const SizedBox(width: 16),
                          const Text('Contrast:'),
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
                            icon: const Icon(Icons.refresh),
                            onPressed: () {
                              setState(() {
                                _brightness = 1.0;
                                _contrast = 1.0;
                              });
                            },
                            tooltip: 'Reset',
                          ),
                        ],
                      ),
                    ),
                    
                    // Image Display
                    Expanded(
                      child: Container(
                        color: Colors.black,
                        child: Center(
                          child: Stack(
                            children: [
                              // Main image with brightness/contrast
                              ColorFiltered(
                                colorFilter: ColorFilter.matrix(
                                  _getColorMatrix(),
                                ),
                                child: Image.memory(
                                  _annotatedImageBytes ?? image.imageBytes,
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
                              // AI detection indicator
                              if (_isDetecting)
                                Positioned(
                                  top: 16,
                                  right: 16,
                                  child: Card(
                                    color: Colors.black87,
                                    child: Padding(
                                      padding: const EdgeInsets.all(12.0),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: const [
                                          SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'AI Analyzing... (may take 60-90s)',
                                            style: TextStyle(color: Colors.white, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              // CAM viewer and overlay buttons
                              if (_annotatedImageBytes != null && !_isDetecting)
                                Positioned(
                                  top: 16,
                                  right: 16,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      // View individual CAM heatmaps button
                                      if (_camHeatmaps.isNotEmpty)
                                        ElevatedButton.icon(
                                          onPressed: () => _showCAMViewer(context),
                                          icon: const Icon(Icons.grid_view, size: 16),
                                          label: Text('View ${_camHeatmaps.length} Heatmaps'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.orange,
                                            foregroundColor: Colors.white,
                                          ),
                                        ),
                                      const SizedBox(height: 8),
                                      // Hide overlays button
                                      ElevatedButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            _annotatedImageBytes = null;
                                          });
                                        },
                                        icon: const Icon(Icons.remove_red_eye, size: 16),
                                        label: const Text('Hide Overlays'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.blue,
                                          foregroundColor: Colors.white,
                                        ),
                                      ),
                                    ],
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

              // Right Sidebar - Annotations & Tools
              Container(
                width: 350,
                color: Colors.grey.shade50,
                child: Column(
                  children: [
                    // Pathology Detection Section
                    Container(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(
                            _isDetecting ? Icons.psychology : Icons.verified,
                            color: _isDetecting ? Colors.orange : Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'AI Anomaly Detection',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  _isDetecting 
                                    ? 'Analyzing image...' 
                                    : image.pathologies.isEmpty
                                      ? 'Analysis complete - No anomalies'
                                      : '${image.pathologies.length} findings detected',
                                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Pathologies List
                    Expanded(
                      child: image.pathologies.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.analytics_outlined,
                                      size: 64,
                                      color: Colors.grey.shade400,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      _isDetecting 
                                        ? 'AI analyzing image...'
                                        : 'No anomalies detected',
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 16,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _isDetecting
                                        ? 'Running computer vision analysis'
                                        : 'This image appears normal with no significant anomalies',
                                      style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 12,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: image.pathologies.length,
                              itemBuilder: (context, index) {
                                final pathology = image.pathologies[index];
                                return _PathologyCard(
                                  pathology: pathology,
                                  onDelete: () {
                                    provider.removePathology(pathology.id);
                                  },
                                  onTap: () {
                                    // Show individual CAM heatmap when clicking on finding
                                    if (_camHeatmaps.isNotEmpty && index < _camHeatmaps.length) {
                                      _showIndividualCAM(context, _camHeatmaps[index], index);
                                    }
                                  },
                                );
                              },
                            ),
                    ),

                    // Add Manual Annotation Button
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: ElevatedButton.icon(
                        onPressed: () => _addManualAnnotation(context),
                        icon: const Icon(Icons.add),
                        label: const Text('Add Manual Annotation'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 48),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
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
    
    // Check if this is a chest X-ray (CR or DX modality)
    final modality = image.metadata.modality?.toUpperCase();
    final isChestXray = modality == 'CR' || modality == 'DX' || modality == 'CXR';
    final bodyPart = image.metadata.bodyPart?.toUpperCase();
    final isChest = bodyPart != null && (bodyPart.contains('CHEST') || bodyPart.contains('THORAX'));
    
    if (!isChestXray && !isChest) {
      // Show message that AI detection is only for chest X-rays
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('AI detection is only available for Chest X-rays (CR/DX modality). Current modality: ${modality ?? "Unknown"}'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OK',
              textColor: Colors.white,
              onPressed: () {},
            ),
          ),
        );
      }
      return;
    }
    
    setState(() {
      _isDetecting = true;
    });

    try {
      // Call Ensemble + CAM detection service
      // Increased timeout to 90 seconds for AI inference + CAM generation
      final response = await http.post(
        Uri.parse('https://8082-igw9baqavkkwm9ak1zoyy-de59bda9.sandbox.novita.ai'),
        headers: {'Content-Type': 'application/octet-stream'},
        body: image.imageBytes,
      ).timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        // New format from ensemble CAM service
        final findings = responseData['findings'] as List;
        
        // Get annotated image with CAM heatmaps
        if (responseData.containsKey('annotated_image')) {
          final annotatedBase64 = responseData['annotated_image'] as String;
          setState(() {
            _annotatedImageBytes = base64.decode(annotatedBase64);
          });
        }
        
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
                content: Text('✓ AI detected ${findings.length} findings - Check annotated image'),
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

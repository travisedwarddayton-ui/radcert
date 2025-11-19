import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/dicom_provider.dart';
import '../models/dicom_image.dart';
import '../services/thumbnail_service.dart';
import 'viewer_screen.dart';

/// Professional Dark-Themed Radiology Workstation Home Screen
class ProfessionalHomeScreen extends StatefulWidget {
  const ProfessionalHomeScreen({super.key});

  @override
  State<ProfessionalHomeScreen> createState() => _ProfessionalHomeScreenState();
}

class _ProfessionalHomeScreenState extends State<ProfessionalHomeScreen> {
  @override
  void initState() {
    super.initState();
    // Load existing cases from GCP on startup
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DicomProvider>().loadExistingCases();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E27),  // Dark navy background
      appBar: AppBar(
        backgroundColor: const Color(0xFF151B3B),
        elevation: 0,
        toolbarHeight: 70,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF00BCD4),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.medical_services, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 16),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'RadCert Radiology Workstation',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Professional DICOM Viewing Platform',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF00BCD4),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          ElevatedButton.icon(
            onPressed: () => _pickAndUploadFile(context),
            icon: const Icon(Icons.add, size: 20),
            label: const Text('Upload Study'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00BCD4),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Consumer<DicomProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.uploadedImages.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Color(0xFF00BCD4)),
                  SizedBox(height: 16),
                  Text(
                    'Loading patient studies...',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            );
          }

          if (provider.uploadedImages.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.folder_open,
                    size: 80,
                    color: Color(0xFF2A3F5F),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'No Patient Studies Found',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Upload DICOM files to begin analysis',
                    style: TextStyle(color: Colors.white38),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton.icon(
                    onPressed: () => _pickAndUploadFile(context),
                    icon: const Icon(Icons.cloud_upload),
                    label: const Text('Upload First Study'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00BCD4),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                    ),
                  ),
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Stats Bar
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  color: Color(0xFF151B3B),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFF2A3F5F), width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    _buildStatCard(
                      icon: Icons.folder_copy,
                      label: 'Total Studies',
                      value: '${provider.uploadedImages.length}',
                      color: const Color(0xFF00BCD4),
                    ),
                    const SizedBox(width: 20),
                    _buildStatCard(
                      icon: Icons.warning_amber,
                      label: 'Findings Detected',
                      value: '${provider.uploadedImages.where((img) => img.pathologies.isNotEmpty).length}',
                      color: const Color(0xFFFF9800),
                    ),
                    const SizedBox(width: 20),
                    _buildStatCard(
                      icon: Icons.check_circle,
                      label: 'Reviewed',
                      value: '0',
                      color: const Color(0xFF4CAF50),
                    ),
                  ],
                ),
              ),

              // Patient Studies Grid
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(20),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _getCrossAxisCount(context),
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.75,
                  ),
                  itemCount: provider.uploadedImages.length,
                  itemBuilder: (context, index) {
                    final image = provider.uploadedImages[index];
                    return _ProfessionalStudyCard(
                      image: image,
                      onTap: () => _openViewer(context, image),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2142),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _getCrossAxisCount(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width > 1400) return 5;
    if (width > 1100) return 4;
    if (width > 800) return 3;
    if (width > 500) return 2;
    return 1;
  }

  Future<void> _pickAndUploadFile(BuildContext context) async {
    try {
      if (kDebugMode) {
        debugPrint('🔘 Upload button clicked - opening file picker');
      }
      
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['dcm', 'dicom'],
        withData: true,
      );

      if (kDebugMode) {
        debugPrint('📁 File picker result: ${result != null ? "File selected" : "No file selected"}');
      }

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        
        if (kDebugMode) {
          debugPrint('📄 Selected file: ${file.name} (${file.bytes?.length ?? 0} bytes)');
        }
        
        if (file.bytes != null && context.mounted) {
          if (kDebugMode) {
            debugPrint('📤 Starting upload process...');
          }
          
          // Show uploading indicator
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
                    Text('Uploading DICOM file...'),
                  ],
                ),
                duration: Duration(seconds: 30),
              ),
            );
          }
          
          await context.read<DicomProvider>().uploadDicomFile(
            fileBytes: file.bytes!,
            fileName: file.name,
          );
          
          if (context.mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.white),
                    const SizedBox(width: 16),
                    Text('✅ ${file.name} uploaded successfully'),
                  ],
                ),
                backgroundColor: Colors.green,
              ),
            );
          }
        } else {
          if (kDebugMode) {
            debugPrint('⚠️ File has no bytes or context unmounted');
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint('ℹ️ User cancelled file selection');
        }
      }
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Upload error: $e');
        debugPrint('Stack trace: $stackTrace');
      }
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 16),
                Expanded(child: Text('Upload failed: $e')),
              ],
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  void _openViewer(BuildContext context, DicomImage image) {
    context.read<DicomProvider>().selectImage(image);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ViewerScreen()),
    );
  }
}

class _ProfessionalStudyCard extends StatefulWidget {
  final DicomImage image;
  final VoidCallback onTap;

  const _ProfessionalStudyCard({
    required this.image,
    required this.onTap,
  });

  @override
  State<_ProfessionalStudyCard> createState() => _ProfessionalStudyCardState();
}

class _ProfessionalStudyCardState extends State<_ProfessionalStudyCard> {
  Uint8List? _thumbnailBytes;
  final ThumbnailService _thumbnailService = ThumbnailService();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  Future<void> _loadThumbnail() async {
    try {
      // If imageBytes exist (uploaded image), use them
      if (widget.image.imageBytes.isNotEmpty) {
        setState(() {
          _thumbnailBytes = widget.image.imageBytes;
          _isLoading = false;
        });
        return;
      }

      // Otherwise, load thumbnail from GCP URL
      if (widget.image.gcpUrl != null) {
        final thumbnail = await _thumbnailService.generateThumbnail(
          gcpUrl: widget.image.gcpUrl!,
          size: 400,
        );
        if (thumbnail != null && mounted) {
          setState(() {
            _thumbnailBytes = thumbnail;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF151B3B),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF2A3F5F), width: 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Thumbnail Image Section
              Expanded(
                flex: 3,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(12),
                      topRight: Radius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF00BCD4),
                          ),
                        )
                      : _thumbnailBytes != null
                          ? ClipRRect(
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(12),
                                topRight: Radius.circular(12),
                              ),
                              child: Image.memory(
                                _thumbnailBytes!,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return const Center(
                                    child: Icon(
                                      Icons.medical_information,
                                      size: 48,
                                      color: Color(0xFF2A3F5F),
                                    ),
                                  );
                                },
                              ),
                            )
                          : const Center(
                              child: Icon(
                                Icons.medical_information,
                                size: 48,
                                color: Color(0xFF2A3F5F),
                              ),
                            ),
                ),
              ),

              // Patient Info Section
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Patient Name
                          Text(
                            widget.image.metadata.patientName ?? 'Unknown Patient',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),

                          // Modality & Date
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00BCD4).withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  widget.image.metadata.modality ?? 'CR',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF00BCD4),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.image.metadata.studyDate != null
                                      ? _formatStudyDate(widget.image.metadata.studyDate!)
                                      : '',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white54,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      // Findings Badge (if any)
                      if (widget.image.pathologies.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF5252).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.warning_amber_rounded,
                                size: 14,
                                color: Color(0xFFFF5252),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${widget.image.pathologies.length} Finding${widget.image.pathologies.length != 1 ? 's' : ''}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFF5252),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatStudyDate(String studyDate) {
    try {
      if (studyDate.length >= 8) {
        final year = studyDate.substring(0, 4);
        final month = studyDate.substring(4, 6);
        final day = studyDate.substring(6, 8);
        return '$month/$day/$year';
      }
      return studyDate;
    } catch (e) {
      return studyDate;
    }
  }
}

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/dicom_provider.dart';
import '../models/dicom_image.dart';
import '../services/thumbnail_service.dart';
import 'viewer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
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
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.medical_services, size: 28),
            SizedBox(width: 12),
            Text(
              'RadCert DICOM Viewer',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: Consumer<DicomProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Processing DICOM file...'),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header Card
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        children: [
                          Icon(
                            Icons.cloud_upload,
                            size: 64,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Upload DICOM Files',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Upload medical imaging files for analysis and visualization',
                            style: Theme.of(context).textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () => _pickAndUploadFile(context),
                            icon: const Icon(Icons.add_photo_alternate),
                            label: const Text('Select DICOM File'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).colorScheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  
                  const SizedBox(height: 24),

                  // Error Message
                  if (provider.error != null)
                    Card(
                      color: Colors.red.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Icon(Icons.error, color: Colors.red.shade700),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                provider.error!,
                                style: TextStyle(color: Colors.red.shade700),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => provider.clearError(),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Uploaded Images Grid
                  if (provider.uploadedImages.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Uploaded Studies (${provider.uploadedImages.length})',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount = constraints.maxWidth > 1200
                            ? 4
                            : constraints.maxWidth > 800
                                ? 3
                                : constraints.maxWidth > 500
                                    ? 2
                                    : 1;
                        
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            childAspectRatio: 0.85,
                          ),
                          itemCount: provider.uploadedImages.length,
                          itemBuilder: (context, index) {
                            final image = provider.uploadedImages[index];
                            return _ImageCard(
                              image: image,
                              onTap: () => _openViewer(context, image),
                              onDelete: () => _deleteImage(context, image),
                            );
                          },
                        );
                      },
                    ),
                  ],

                  // Empty State
                  if (provider.uploadedImages.isEmpty) ...[
                    const SizedBox(height: 48),
                    Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.folder_open,
                            size: 80,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No DICOM files uploaded yet',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Click the button above to upload your first file',
                            style: TextStyle(color: Colors.grey.shade500),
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
    );
  }

  Future<void> _pickAndUploadFile(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['dcm', 'dicom', 'png', 'jpg', 'jpeg'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        
        if (file.bytes != null) {
          if (context.mounted) {
            await context.read<DicomProvider>().uploadDicomFile(
              fileBytes: file.bytes!,
              fileName: file.name,
            );
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error picking file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _openViewer(BuildContext context, DicomImage image) {
    context.read<DicomProvider>().selectImage(image);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const ViewerScreen(),
      ),
    );
  }

  Future<void> _deleteImage(BuildContext context, DicomImage image) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Study'),
        content: Text('Are you sure you want to delete ${image.fileName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<DicomProvider>().deleteImage(image.id);
    }
  }
}

class _ImageCard extends StatefulWidget {
  final DicomImage image;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ImageCard({
    required this.image,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_ImageCard> createState() => _ImageCardState();
}

class _ImageCardState extends State<_ImageCard> {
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
          size: 300,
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image Preview with Thumbnail
            Expanded(
              child: Container(
                color: Colors.black,
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : _thumbnailBytes != null
                        ? Image.memory(
                            _thumbnailBytes!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const Center(
                                child: Icon(
                                  Icons.medical_information,
                                  size: 48,
                                  color: Colors.grey,
                                ),
                              );
                            },
                          )
                        : const Center(
                            child: Icon(
                              Icons.medical_information,
                              size: 48,
                              color: Colors.grey,
                            ),
                          ),
              ),
            ),
            // Info Section
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Patient Name (Primary)
                  Text(
                    widget.image.metadata.patientName ?? 'Unknown Patient',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  // Modality Badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          widget.image.metadata.modality ?? 'CR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        widget.image.metadata.studyDate != null 
                            ? _formatStudyDate(widget.image.metadata.studyDate!)
                            : '',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.image.pathologies.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.shade100,
                            borderRadius: BorderRadius.circular(12),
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
                                '${widget.image.pathologies.length} finding${widget.image.pathologies.length != 1 ? 's' : ''}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.red.shade900,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.delete, size: 20),
                        onPressed: widget.onDelete,
                        color: Colors.red.shade400,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatStudyDate(String studyDate) {
    try {
      // DICOM date format: YYYYMMDD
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

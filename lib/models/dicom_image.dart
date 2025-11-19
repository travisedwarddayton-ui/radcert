import 'dart:typed_data';
import 'measurement.dart';

class DicomImage {
  final String id;
  final String fileName;
  final Uint8List imageBytes;
  final String? gcpUrl;
  final DateTime uploadedAt;
  final DicomMetadata metadata;
  final List<PathologyAnnotation> pathologies;
  final List<Measurement> measurements;

  DicomImage({
    required this.id,
    required this.fileName,
    required this.imageBytes,
    this.gcpUrl,
    required this.uploadedAt,
    required this.metadata,
    this.pathologies = const [],
    this.measurements = const [],
  });

  DicomImage copyWith({
    String? id,
    String? fileName,
    Uint8List? imageBytes,
    String? gcpUrl,
    DateTime? uploadedAt,
    DicomMetadata? metadata,
    List<PathologyAnnotation>? pathologies,
    List<Measurement>? measurements,
  }) {
    return DicomImage(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      imageBytes: imageBytes ?? this.imageBytes,
      gcpUrl: gcpUrl ?? this.gcpUrl,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      metadata: metadata ?? this.metadata,
      pathologies: pathologies ?? this.pathologies,
      measurements: measurements ?? this.measurements,
    );
  }
}

class DicomMetadata {
  final String? patientName;
  final String? patientId;
  final String? studyDate;
  final String? modality;
  final String? bodyPart;
  final int? imageWidth;
  final int? imageHeight;
  final String? studyDescription;
  final String? seriesDescription;

  DicomMetadata({
    this.patientName,
    this.patientId,
    this.studyDate,
    this.modality,
    this.bodyPart,
    this.imageWidth,
    this.imageHeight,
    this.studyDescription,
    this.seriesDescription,
  });

  Map<String, dynamic> toJson() {
    return {
      'patientName': patientName,
      'patientId': patientId,
      'studyDate': studyDate,
      'modality': modality,
      'bodyPart': bodyPart,
      'imageWidth': imageWidth,
      'imageHeight': imageHeight,
      'studyDescription': studyDescription,
      'seriesDescription': seriesDescription,
    };
  }
}

class PathologyAnnotation {
  final String id;
  final String type;
  final String description;
  final double? confidence;
  final AnnotationRegion? region;
  final String severity;

  PathologyAnnotation({
    required this.id,
    required this.type,
    required this.description,
    this.confidence,
    this.region,
    this.severity = 'Unknown',
  });
}

class AnnotationRegion {
  final double x;
  final double y;
  final double width;
  final double height;

  AnnotationRegion({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });
}

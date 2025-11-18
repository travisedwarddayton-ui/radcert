import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class ThumbnailService {
  static const String _thumbnailEndpoint = 'https://8085-igw9baqavkkwm9ak1zoyy-5c13a017.sandbox.novita.ai';
  
  Future<Uint8List?> generateThumbnail({
    required String gcpUrl,
    int size = 200,
  }) async {
    try {
      final response = await http.post(
        Uri.parse(_thumbnailEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'url': gcpUrl, 'size': size}),
      ).timeout(const Duration(seconds: 15));
      
      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        return base64.decode(responseData['thumbnail'] as String);
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}

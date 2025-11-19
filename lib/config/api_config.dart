import 'package:flutter/foundation.dart';

/// API Configuration - Environment-aware endpoint URLs
class ApiConfig {
  // Detect if running in production (deployed) or development (sandbox)
  static bool get isProduction {
    // In production, the app URL will be the Firebase hosting URL
    // In development, it will be localhost or sandbox URL
    if (kIsWeb) {
      // Check if we're on the production Firebase domain
      final currentUrl = Uri.base.toString();
      return currentUrl.contains('europe-west4.hosted.app') ||
          currentUrl.contains('firebaseapp.com');
    }
    return false;
  }

  // Base URL for backend services (sandbox) - without https:// prefix
  // TEMPORARY: Using sandbox backends for production until Cloud Run deployment
  static const String _sandboxBaseUrl = 
      'igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';

  static String get baseUrl => 'https://$_sandboxBaseUrl';

  // Service endpoints - All pointing to sandbox for now
  static String get uploadProxyEndpoint => 'https://8080-$_sandboxBaseUrl';

  static String get downloadProxyEndpoint => 'https://8080-$_sandboxBaseUrl/download';

  static String get dicomConverterEndpoint => 
      'https://8081-igw9baqavkkwm9ak1zoyy-5c13a017.sandbox.novita.ai';

  static String get chestXrayAiEndpoint => 'https://8083-$_sandboxBaseUrl';

  static String get multiPurposeAiEndpoint => 'https://8084-$_sandboxBaseUrl';

  static String get thumbnailEndpoint => 'https://8085-$_sandboxBaseUrl';

  static String get anonymizationEndpoint => 'https://8086-$_sandboxBaseUrl';

  static String get measurementEndpoint => 'https://8087-$_sandboxBaseUrl';

  // Debug info
  static void printConfig() {
    if (kDebugMode) {
      print('🔧 API Configuration:');
      print('   Environment: ${isProduction ? "PRODUCTION" : "DEVELOPMENT"}');
      print('   Backend: SANDBOX (temporary)');
      print('   Base URL: $baseUrl');
      print('   Upload Proxy: $uploadProxyEndpoint');
      print('   Measurement Service: $measurementEndpoint');
    }
  }
}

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

  // Base URL for production backend services
  // TODO: Replace with your actual production backend URL when deployed
  static const String _productionBaseUrl = 'https://your-production-backend.com';
  
  // Base URL for development backend services (sandbox)
  static const String _developmentBaseUrl = 
      'https://igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';

  static String get baseUrl => isProduction ? _productionBaseUrl : _developmentBaseUrl;

  // Service endpoints
  static String get uploadProxyEndpoint => isProduction
      ? '$_productionBaseUrl/upload'
      : 'https://8080-$_developmentBaseUrl';

  static String get downloadProxyEndpoint => isProduction
      ? '$_productionBaseUrl/download'
      : 'https://8080-$_developmentBaseUrl/download';

  static String get dicomConverterEndpoint => isProduction
      ? '$_productionBaseUrl/convert'
      : 'https://8081-igw9baqavkkwm9ak1zoyy-5c13a017.sandbox.novita.ai';

  static String get chestXrayAiEndpoint => isProduction
      ? '$_productionBaseUrl/ai/chest-xray'
      : 'https://8083-$_developmentBaseUrl';

  static String get multiPurposeAiEndpoint => isProduction
      ? '$_productionBaseUrl/ai/multi-purpose'
      : 'https://8084-$_developmentBaseUrl';

  static String get thumbnailEndpoint => isProduction
      ? '$_productionBaseUrl/thumbnail'
      : 'https://8085-$_developmentBaseUrl';

  static String get anonymizationEndpoint => isProduction
      ? '$_productionBaseUrl/anonymize'
      : 'https://8086-$_developmentBaseUrl';

  static String get measurementEndpoint => isProduction
      ? '$_productionBaseUrl/measurement'
      : 'https://8087-$_developmentBaseUrl';

  // Debug info
  static void printConfig() {
    if (kDebugMode) {
      print('🔧 API Configuration:');
      print('   Environment: ${isProduction ? "PRODUCTION" : "DEVELOPMENT"}');
      print('   Base URL: $baseUrl');
      print('   Upload Proxy: $uploadProxyEndpoint');
      print('   Measurement Service: $measurementEndpoint');
    }
  }
}

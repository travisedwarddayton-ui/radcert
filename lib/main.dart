import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/dicom_provider.dart';
import 'screens/professional_home_screen.dart';

void main() {
  runApp(const RadCertApp());
}

class RadCertApp extends StatelessWidget {
  const RadCertApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => DicomProvider()..initializeGCPStorage(),
      child: MaterialApp(
        title: 'RadCert DICOM Viewer',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1976D2),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            centerTitle: true,
            elevation: 2,
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        home: const ProfessionalHomeScreen(),
      ),
    );
  }
}

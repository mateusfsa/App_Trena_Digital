import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/project_provider.dart';
import 'screens/login_screen.dart';

/// Câmeras disponíveis no dispositivo, descobertas uma única vez no startup.
List<CameraDescription> availableCamerasList = const [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    availableCamerasList = await availableCameras();
  } catch (_) {
    availableCamerasList = const [];
  }
  runApp(const TrenaApp());
}

class TrenaApp extends StatelessWidget {
  const TrenaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProjectProvider()),
      ],
      child: MaterialApp(
        title: 'Trena',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF1565C0),
          useMaterial3: true,
        ),
        home: const LoginScreen(),
      ),
    );
  }
}

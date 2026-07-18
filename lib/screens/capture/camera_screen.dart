import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../main.dart';

/// Passo 3 — Capturar Foto. Retorna o caminho do arquivo da foto.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _initializing = true;
  bool _taking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final granted = await Permission.camera.request();
    if (!granted.isGranted) {
      setState(() {
        _initializing = false;
        _error = 'Permissão de câmera negada.';
      });
      return;
    }
    if (availableCamerasList.isEmpty) {
      setState(() {
        _initializing = false;
        _error = 'Nenhuma câmera disponível.';
      });
      return;
    }
    final controller = CameraController(
      availableCamerasList.first,
      ResolutionPreset.high,
      enableAudio: false,
    );
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _initializing = false;
      });
    } catch (e) {
      setState(() {
        _initializing = false;
        _error = 'Falha ao iniciar a câmera.';
      });
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || _taking) return;
    setState(() => _taking = true);
    try {
      final file = await controller.takePicture();
      if (!mounted) return;
      Navigator.pop(context, file.path);
    } catch (_) {
      if (mounted) setState(() => _taking = false);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Fotografar o local'),
      ),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.white)),
                )
              : Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Center(child: CameraPreview(_controller!)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: FloatingActionButton.large(
                        onPressed: _taking ? null : _capture,
                        child: _taking
                            ? const CircularProgressIndicator()
                            : const Icon(Icons.camera_alt),
                      ),
                    ),
                  ],
                ),
    );
  }
}

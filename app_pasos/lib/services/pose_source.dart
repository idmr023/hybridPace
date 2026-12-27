// Fuente de posturas para contar repeticiones: la cámara del teléfono con el
// detector de postura de ML Kit, todo en el teléfono (no se graba ni se sube
// video). La lógica de conteo (utils/rep_counter.dart) no depende de esto.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../utils/rep_counter.dart';

abstract class PoseSource {
  /// Solo en Android y iOS hay detector de postura.
  bool get supported;

  /// Abre la cámara. Lanza una excepción con el motivo si no se puede.
  Future<void> open();

  /// Posturas detectadas, una por cuadro analizado.
  Stream<PoseFrame> get frames;

  /// Vista de la cámara (o un marcador si no hay).
  Widget preview();

  Future<void> close();
}

const _jointOf = {
  Joint.leftShoulder: PoseLandmarkType.leftShoulder,
  Joint.rightShoulder: PoseLandmarkType.rightShoulder,
  Joint.leftElbow: PoseLandmarkType.leftElbow,
  Joint.rightElbow: PoseLandmarkType.rightElbow,
  Joint.leftWrist: PoseLandmarkType.leftWrist,
  Joint.rightWrist: PoseLandmarkType.rightWrist,
  Joint.leftHip: PoseLandmarkType.leftHip,
  Joint.rightHip: PoseLandmarkType.rightHip,
  Joint.leftKnee: PoseLandmarkType.leftKnee,
  Joint.rightKnee: PoseLandmarkType.rightKnee,
  Joint.leftAnkle: PoseLandmarkType.leftAnkle,
  Joint.rightAnkle: PoseLandmarkType.rightAnkle,
};

class CameraPoseSource implements PoseSource {
  CameraController? _controller;
  PoseDetector? _detector;
  final _out = StreamController<PoseFrame>.broadcast();
  bool _busy = false;
  CameraDescription? _camera;

  @override
  bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Stream<PoseFrame> get frames => _out.stream;

  @override
  Future<void> open() async {
    if (!supported) throw Exception('La cámara cuenta repeticiones en el teléfono (Android o iPhone).');
    final cams = await availableCameras();
    if (cams.isEmpty) throw Exception('No se encontró cámara');
    // La frontal, para verte mientras lo haces.
    _camera = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
    final c = CameraController(
      _camera!,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
    );
    try {
      await c.initialize();
    } on CameraException catch (e) {
      throw Exception(e.code == 'CameraAccessDenied' ? 'Permite el acceso a la cámara para contar tus repeticiones' : 'No se pudo abrir la cámara');
    }
    _controller = c;
    _detector = PoseDetector(options: PoseDetectorOptions(mode: PoseDetectionMode.stream));
    await c.startImageStream(_onImage);
  }

  InputImage? _toInput(CameraImage image) {
    final cam = _camera!;
    final rotation = InputImageRotationValue.fromRawValue(Platform.isIOS ? cam.sensorOrientation : _androidRotation(cam));
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (rotation == null || format == null || image.planes.isEmpty) return null;
    final ok = Platform.isAndroid ? format == InputImageFormat.nv21 : format == InputImageFormat.bgra8888;
    if (!ok || image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  // El teléfono queda quieto en vertical durante la serie.
  int _androidRotation(CameraDescription cam) {
    const device = 0; // DeviceOrientation.portraitUp
    return cam.lensDirection == CameraLensDirection.front
        ? (cam.sensorOrientation + device) % 360
        : (cam.sensorOrientation - device + 360) % 360;
  }

  Future<void> _onImage(CameraImage image) async {
    if (_busy || _detector == null) return; // se salta cuadros si va atrasado
    _busy = true;
    try {
      final input = _toInput(image);
      if (input == null) return;
      final poses = await _detector!.processImage(input);
      if (_out.isClosed) return;
      if (poses.isEmpty) {
        _out.add(const {});
        return;
      }
      final lm = poses.first.landmarks;
      _out.add({
        for (final e in _jointOf.entries)
          if (lm[e.value] != null) e.key: JointPoint(lm[e.value]!.x, lm[e.value]!.y, lm[e.value]!.likelihood),
      });
    } catch (_) {
      // Un cuadro que falla no corta la serie.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget preview() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return const ColoredBox(color: Colors.black);
    return CameraPreview(c);
  }

  @override
  Future<void> close() async {
    final c = _controller;
    _controller = null;
    try {
      if (c != null && c.value.isStreamingImages) await c.stopImageStream();
    } on PlatformException catch (_) {}
    await c?.dispose();
    await _detector?.close();
    _detector = null;
    await _out.close();
  }
}

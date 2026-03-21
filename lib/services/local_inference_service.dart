import 'dart:async';
import 'dart:io';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

/// Metadatos de un modelo local.
class LocalModelInfo {
  final String fileName;       // nombre exacto del .gguf en el dispositivo
  final String? visionFileName; // nombre del .gguf de vision (mmproj) opcional
  final int sizeBytes;         // tamaño esperado del modelo principal
  final int? visionSizeBytes;   // tamaño esperado del modelo de visión

  const LocalModelInfo({
    required this.fileName,
    this.visionFileName,
    required this.sizeBytes,
    this.visionSizeBytes,
  });
}

/// Registry de modelos.
const Map<String, LocalModelInfo> kLocalModels = {
  'qwen3:2b': LocalModelInfo(
    fileName: 'Qwen3.5-2B-Q4_K_M.gguf',
    sizeBytes: 1000000000, 
    visionFileName: 'mmproj-Qwen3.5-2B-BF16.gguf',
    visionSizeBytes: 500000000, 
  ),
  'qwen3:4b': LocalModelInfo(
    fileName: 'Qwen3.5-4B-Q4_K_M.gguf',
    sizeBytes: 2000000000, 
    visionFileName: 'mmproj-Qwen3.5-4B-BF16.gguf',
    visionSizeBytes: 500000000,
  ),
};

class ModelLocation {
  final String path;
  final String? visionPath;
  final ModelSource source;
  const ModelLocation(this.path, this.source, {this.visionPath});
}

enum ModelSource { externalStorage, appDocuments, notFound }

class LocalInferenceService {
  LocalInferenceService._();
  static final LocalInferenceService instance = LocalInferenceService._();

  LlamaEngine? _engine;
  String? _loadedModelApiValue;
  bool _loadedWithVision = false;

  static int gpuLayers = 5;

  Future<ModelLocation> findModel(String apiValue) async {
    final info = kLocalModels[apiValue];
    if (info == null) return const ModelLocation('', ModelSource.notFound);

    String? path;
    String? visionPath;
    ModelSource source = ModelSource.notFound;

    final extDir = await getExternalStorageDirectory();
    if (extDir != null) {
      final baseDir = '${extDir.path}/models';
      final p = '$baseDir/${info.fileName}';
      if (await _fileExists(p, info.fileName, info.sizeBytes)) {
        path = p;
        source = ModelSource.externalStorage;
        if (info.visionFileName != null) {
          final vp = '$baseDir/${info.visionFileName}';
          if (await _fileExists(vp, info.visionFileName!, info.visionSizeBytes ?? 0)) {
            visionPath = vp;
          }
        }
      }
    }

    if (source == ModelSource.notFound) {
      final baseDir = '/sdcard/models';
      final p = '$baseDir/${info.fileName}';
      if (await _fileExists(p, info.fileName, info.sizeBytes)) {
        path = p;
        source = ModelSource.externalStorage;
        if (info.visionFileName != null) {
          final vp = '$baseDir/${info.visionFileName}';
          if (await _fileExists(vp, info.visionFileName!, info.visionSizeBytes ?? 0)) {
            visionPath = vp;
          }
        }
      }
    }

    return ModelLocation(path ?? '', source, visionPath: visionPath);
  }

  Future<bool> _fileExists(String path, String fileName, int expectedSize) async {
    final file = File(path);
    if (!await file.exists()) return false;
    final stat = await file.stat();
    return stat.size > (expectedSize * 0.85).toInt();
  }

  Future<bool> isAvailable(String apiValue) async {
    final loc = await findModel(apiValue);
    return loc.source != ModelSource.notFound;
  }

  Future<void> _loadModel(String apiValue, {bool withVision = false}) async {
    if (_loadedModelApiValue == apiValue &&
        _engine != null &&
        _loadedWithVision == withVision) return;

    print("🔄 Recargando con llamadart: $apiValue (Visión: $withVision)");

    await _unload();

    final loc = await findModel(apiValue);
    if (loc.source == ModelSource.notFound) {
      throw Exception('Modelo no encontrado.');
    }

    _engine = LlamaEngine(LlamaBackend());
    
    // Configurar logs opcionalmente
    await _engine!.setLogLevel(LlamaLogLevel.none);

    // Cargar modelo base con ModelParams
    await _engine!.loadModel(
      loc.path,
      modelParams: ModelParams(
        gpuLayers: gpuLayers,
        contextSize: 8192,
      ),
    );

    // Cargar proyector si es necesario
    final effectiveVisionPath = withVision ? loc.visionPath : null;
    if (effectiveVisionPath != null) {
      print("👁️ Cargando proyector multimodal: $effectiveVisionPath");
      await _engine!.loadMultimodalProjector(effectiveVisionPath);
    }

    _loadedModelApiValue = apiValue;
    _loadedWithVision = (effectiveVisionPath != null);
  }

  Future<void> _unload() async {
    if (_engine != null) {
      await _engine!.dispose();
      _engine = null;
      _loadedModelApiValue = null;
      _loadedWithVision = false;
    }
  }

  Future<String> expectedCopyPath(String apiValue) async {
    final info = kLocalModels[apiValue]!;
    final extDir = await getExternalStorageDirectory();
    if (extDir != null) return '${extDir.path}/models/${info.fileName}';
    return '/sdcard/models/${info.fileName}';
  }

  Future<String> generate({
    required String apiValue,
    required String prompt,
    String? systemPrompt,
    List<Map<String, dynamic>>? history,
    File? imageFile,
    void Function(String token)? onToken,
  }) async {
    await _loadModel(apiValue, withVision: imageFile != null);

    final buffer = StringBuffer();
    
    // Construir mensaje multimodal o simple
    final List<LlamaChatMessage> messages = [
      // Identidad de Sphxric vía sistema
      LlamaChatMessage.fromText(
        role: LlamaChatRole.system,
        text: systemPrompt ?? "Eres Sphxric, un asistente de IA avanzado, amigable y conciso.",
      ),
      // Historial de mensajes (si existe)
      if (history != null)
        ...history.reversed.map((msg) {
          final bool isBot = msg['isBot'] == 1;
          return LlamaChatMessage.fromText(
            role: isBot ? LlamaChatRole.assistant : LlamaChatRole.user,
            text: msg['content'] ?? '',
          );
        }),
      LlamaChatMessage.withContent(
        role: LlamaChatRole.user,
        content: [
          if (imageFile != null) LlamaImageContent(path: imageFile.path),
          LlamaTextContent(prompt),
        ],
      ),
    ];

    // Stream de respuesta
    final responseStream = _engine!.create(messages);

    await for (final chunk in responseStream) {
      final content = chunk.choices.first.delta.content;
      if (content != null) {
        buffer.write(content);
        onToken?.call(content);
      }
    }

    return buffer.toString().trim();
  }

  Future<void> dispose() => _unload();
}

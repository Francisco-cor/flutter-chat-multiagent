import 'dart:async';
import 'dart:io';
import 'package:llama_cpp_dart/llama_cpp_dart.dart';
import 'package:path_provider/path_provider.dart';

/// Metadatos de un modelo local.
class LocalModelInfo {
  final String fileName;  // nombre exacto del .gguf en el dispositivo
  final int sizeBytes;    // tamaño esperado (para validar que está completo)

  const LocalModelInfo({required this.fileName, required this.sizeBytes});
}

/// Registry de modelos. El fileName debe coincidir exactamente con el archivo
/// que copias al dispositivo via USB.
const Map<String, LocalModelInfo> kLocalModels = {
  'qwen3:2b': LocalModelInfo(
    fileName: 'qwen3-2b-q4_k_m.gguf',
    sizeBytes: 1_530_000_000,
  ),
  'qwen3:4b': LocalModelInfo(
    fileName: 'qwen3-4b-q4_k_m.gguf',
    sizeBytes: 2_600_000_000,
  ),
};

/// Resultado de buscar un modelo en el dispositivo.
class ModelLocation {
  final String path;
  final ModelSource source;
  const ModelLocation(this.path, this.source);
}

enum ModelSource { externalStorage, appDocuments, notFound }

class LocalInferenceService {
  LocalInferenceService._();
  static final LocalInferenceService instance = LocalInferenceService._();

  LlamaParent? _llamaParent;
  String? _loadedModelApiValue;

  // ── GPU layers (ajustable por device) ─────────────────────────────────────
  // Pixel 7 Pro (Tensor G2, Mali G710): prueba con 20-32 capas en GPU (Vulkan)
  // S10+ Exynos: 0 (CPU) — el driver Vulkan de Mali no siempre es estable
  // S10+ Snapdragon: prueba con 15-20
  static int gpuLayers = 0; // cambia aquí o expón como setting en la app

  // ── Búsqueda de archivo ────────────────────────────────────────────────────

  /// Busca el GGUF en este orden de prioridad:
  ///   1. Android/data/[pkg]/files/models/  ← pegas aquí via USB (sin permisos)
  ///   2. /sdcard/models/                   ← alternativa con cable
  ///   3. getApplicationDocumentsDirectory() ← si lo descargaste antes
  Future<ModelLocation> findModel(String apiValue) async {
    final info = kLocalModels[apiValue];
    if (info == null) return const ModelLocation('', ModelSource.notFound);

    // 1. External app-specific directory (visible via USB, sin READ_EXTERNAL_STORAGE)
    final extDir = await getExternalStorageDirectory();
    if (extDir != null) {
      final extPath = '${extDir.path}/models/${info.fileName}';
      if (await _fileExists(extPath)) {
        return ModelLocation(extPath, ModelSource.externalStorage);
      }
      // Crea la carpeta para que el usuario sepa donde copiar
      await Directory('${extDir.path}/models').create(recursive: true);
    }

    // 2. /sdcard/models/ (requiere READ_EXTERNAL_STORAGE en Android <10)
    final sdcardPath = '/sdcard/models/${info.fileName}';
    if (await _fileExists(sdcardPath)) {
      return ModelLocation(sdcardPath, ModelSource.externalStorage);
    }

    // 3. App documents (si se descargó previamente)
    final docsDir = await getApplicationDocumentsDirectory();
    final docsPath = '${docsDir.path}/local_models/${info.fileName}';
    if (await _fileExists(docsPath)) {
      return ModelLocation(docsPath, ModelSource.appDocuments);
    }

    return const ModelLocation('', ModelSource.notFound);
  }

  Future<bool> _fileExists(String path) async {
    final file = File(path);
    if (!await file.exists()) return false;
    final info = kLocalModels.entries
        .firstWhere((e) => path.endsWith(e.value.fileName),
            orElse: () => const MapEntry('', LocalModelInfo(fileName: '', sizeBytes: 0)))
        .value;
    if (info.sizeBytes == 0) return true; // no podemos validar
    final stat = await file.stat();
    return stat.size > (info.sizeBytes * 0.85).toInt();
  }

  /// True si el modelo está disponible (en cualquier ubicación).
  Future<bool> isAvailable(String apiValue) async {
    final loc = await findModel(apiValue);
    return loc.source != ModelSource.notFound;
  }

  /// Ruta canónica donde el usuario debe copiar los archivos via USB.
  /// Se muestra en la UI para guiar al usuario.
  Future<String> expectedCopyPath(String apiValue) async {
    final info = kLocalModels[apiValue]!;
    final extDir = await getExternalStorageDirectory();
    if (extDir != null) return '${extDir.path}/models/${info.fileName}';
    return '/sdcard/models/${info.fileName}';
  }

  // ── Carga del modelo ───────────────────────────────────────────────────────

  Future<void> _loadModel(String apiValue) async {
    if (_loadedModelApiValue == apiValue && _llamaParent != null) return;

    await _unload();

    final loc = await findModel(apiValue);
    if (loc.source == ModelSource.notFound) {
      throw Exception('Modelo no encontrado. Copia el archivo .gguf al dispositivo.');
    }

    final modelParams = ModelParams()
      ..nGpuLayers = gpuLayers;

    final contextParams = ContextParams()
      ..nCtx = 2048
      ..nBatch = 512
      ..nThreads = 4
      ..nThreadsBatch = 4
      ..nPredict = 512;

    final samplerParams = SamplerParams()
      ..temp = 0.7
      ..topK = 40
      ..topP = 0.9;

    final loadCmd = LlamaLoad(
      path: loc.path,
      modelParams: modelParams,
      contextParams: contextParams,
      samplingParams: samplerParams,
    );

    // ChatMLFormat = template <|im_start|> / <|im_end|> que usa Qwen3
    _llamaParent = LlamaParent(loadCmd, ChatMLFormat());
    await _llamaParent!.init();
    _loadedModelApiValue = apiValue;
  }

  Future<void> _unload() async {
    if (_llamaParent != null) {
      await _llamaParent!.dispose();
      _llamaParent = null;
      _loadedModelApiValue = null;
    }
  }

  // ── Inferencia ─────────────────────────────────────────────────────────────

  Future<String> generate({
    required String apiValue,
    required String prompt,
    void Function(String token)? onToken,
  }) async {
    await _loadModel(apiValue);

    final buffer = StringBuffer();
    final completer = Completer<String>();
    late StreamSubscription<String> tokenSub;
    late StreamSubscription<CompletionEvent> doneSub;

    tokenSub = _llamaParent!.stream.listen((token) {
      buffer.write(token);
      onToken?.call(token);
    });

    final promptId = await _llamaParent!.sendPrompt(prompt);

    doneSub = _llamaParent!.completions.listen((event) {
      if (event.promptId == promptId && !completer.isCompleted) {
        tokenSub.cancel();
        doneSub.cancel();
        if (event.success) {
          completer.complete(buffer.toString().trim());
        } else {
          completer.completeError(event.errorDetails ?? 'Error en inferencia local');
        }
      }
    });

    return completer.future;
  }

  Future<void> dispose() => _unload();
}

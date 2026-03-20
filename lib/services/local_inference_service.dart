import 'dart:io';
import 'package:dio/dio.dart';
import 'package:llama_cpp_dart/llama_cpp_dart.dart';
import 'package:path_provider/path_provider.dart';

/// Metadatos de un modelo local descargable
class LocalModelInfo {
  final String fileName;   // nombre del archivo .gguf
  final String downloadUrl; // URL de descarga (HuggingFace, S3, etc.)
  final int sizeBytes;     // tamaño aproximado para mostrar progreso

  const LocalModelInfo({
    required this.fileName,
    required this.downloadUrl,
    required this.sizeBytes,
  });
}

/// Registry de modelos locales disponibles.
/// Cambia las URLs a tus propios buckets S3 o HuggingFace.
const Map<String, LocalModelInfo> kLocalModels = {
  'qwen3:2b': LocalModelInfo(
    fileName: 'qwen3-2b-q4_k_m.gguf',
    // URL de HuggingFace — reemplaza por tu S3 si prefieres
    downloadUrl:
        'https://huggingface.co/Qwen/Qwen3-2B-GGUF/resolve/main/qwen3-2b-q4_k_m.gguf',
    sizeBytes: 1_530_000_000, // ~1.5 GB
  ),
  'qwen3:4b': LocalModelInfo(
    fileName: 'qwen3-4b-q4_k_m.gguf',
    downloadUrl:
        'https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/qwen3-4b-q4_k_m.gguf',
    sizeBytes: 2_600_000_000, // ~2.6 GB
  ),
};

class LocalInferenceService {
  LocalInferenceService._();
  static final LocalInferenceService instance = LocalInferenceService._();

  Llama? _llama;
  String? _loadedModelApiValue;

  // ── Rutas ──────────────────────────────────────────────────────────────────

  Future<Directory> get _modelsDir async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/local_models');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<String> modelFilePath(String apiValue) async {
    final info = kLocalModels[apiValue]!;
    final dir = await _modelsDir;
    return '${dir.path}/${info.fileName}';
  }

  // ── Estado ─────────────────────────────────────────────────────────────────

  /// Devuelve true si el archivo del modelo ya está descargado y completo.
  Future<bool> isDownloaded(String apiValue) async {
    final info = kLocalModels[apiValue];
    if (info == null) return false;
    final path = await modelFilePath(apiValue);
    final file = File(path);
    if (!await file.exists()) return false;
    // Verificación básica de tamaño (> 90% del esperado)
    final stat = await file.stat();
    return stat.size > (info.sizeBytes * 0.9).toInt();
  }

  // ── Descarga ───────────────────────────────────────────────────────────────

  /// Descarga el modelo mostrando progreso via [onProgress] (0.0 → 1.0).
  /// Lanza [CancelToken] si se cancela.
  Future<void> download(
    String apiValue, {
    required void Function(double progress, int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final info = kLocalModels[apiValue]!;
    final savePath = await modelFilePath(apiValue);
    final dio = Dio();

    await dio.download(
      info.downloadUrl,
      savePath,
      cancelToken: cancelToken,
      onReceiveProgress: (received, total) {
        final realTotal = total > 0 ? total : info.sizeBytes;
        onProgress(received / realTotal, received, realTotal);
      },
      options: Options(responseType: ResponseType.stream),
    );
  }

  /// Elimina el archivo del modelo del dispositivo.
  Future<void> delete(String apiValue) async {
    final path = await modelFilePath(apiValue);
    final file = File(path);
    if (await file.exists()) await file.delete();
    // Liberar de memoria si estaba cargado
    if (_loadedModelApiValue == apiValue) {
      _llama?.dispose();
      _llama = null;
      _loadedModelApiValue = null;
    }
  }

  // ── Inferencia ─────────────────────────────────────────────────────────────

  /// Genera una respuesta usando el modelo local.
  /// [onToken] permite streaming token a token (opcional).
  Future<String> generate({
    required String apiValue,
    required String prompt,
    void Function(String token)? onToken,
  }) async {
    final path = await modelFilePath(apiValue);

    // Cargar modelo si cambió o no está cargado
    if (_loadedModelApiValue != apiValue || _llama == null) {
      _llama?.dispose();
      _llama = Llama(
        path,
        params: ModelParams()..nGpuLayers = 0, // CPU por defecto; cambia a 99 si hay GPU
        contextParams: ContextParams()
          ..nCtx = 2048
          ..seed = 42,
        samplingParams: SamplingParams()
          ..temp = 0.7
          ..topK = 40
          ..topP = 0.9,
      );
      _loadedModelApiValue = apiValue;
    }

    // Chat template de Qwen3
    final formatted =
        '<|im_start|>system\nYou are a helpful assistant.<|im_end|>\n'
        '<|im_start|>user\n$prompt<|im_end|>\n'
        '<|im_start|>assistant\n';

    _llama!.setPrompt(formatted);

    final buffer = StringBuffer();
    while (true) {
      final (token, done) = _llama!.getNext();
      buffer.write(token);
      onToken?.call(token);
      if (done) break;
    }

    return buffer.toString().trim();
  }

  void dispose() {
    _llama?.dispose();
    _llama = null;
    _loadedModelApiValue = null;
  }
}

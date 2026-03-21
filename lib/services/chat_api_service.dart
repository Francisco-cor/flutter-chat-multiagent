import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'local_inference_service.dart';

enum AIModel {
  qwen3_2b('qwen3:2b', 'Qwen3 2B', 'On-device · 2B params'),
  qwen3_4b('qwen3:4b', 'Qwen3 4B', 'On-device · 4B params'),
  gemini25Pro('gemini-2.5-pro', 'Gemini 2.5 Pro', 'Balanceado y potente'),
  gemini25Flash('gemini-2.5-flash', 'Gemini 2.5 Flash', 'Respuesta rápida'),
  gemini25Lite('gemini-2.5-flash-lite', 'Gemini 2.5 Lite', 'Ultra ligero (Edge)'),
  gemini30Preview('gemini-3.0-pro-preview', 'Gemini 3.0 Preview', 'Razonamiento avanzado'),
  gpt5Low('gpt-5-low', 'GPT-5 Low', 'Tareas simples'),
  gpt5High('gpt-5-high', 'GPT-5 High', 'Alta complejidad');

  final String apiValue;
  final String displayName;
  final String description;

  const AIModel(this.apiValue, this.displayName, this.description);
}

class ChatApiService {
  // --- CONFIGURACIÓN DE RED ---

  // Getter dinámico para la URL base
  String get _baseUrl {
    if (Platform.isAndroid) {
      // 10.0.2.2 es el "localhost" del host visto desde el Emulador Android
      // Si usas un DISPOSITIVO FÍSICO, cambia esto por tu IP local (ej: 192.168.1.x)
      return "http://158.69.223.226:8005/api/v1";
    }
    // Para iOS Simulator o Web
    return "http://localhost:8005/api/v1";
  }

  AIModel _currentModel = AIModel.qwen3_2b;
  bool _useSearch = false;

  AIModel get currentModel => _currentModel;

  /// Devuelve true si el modelo corre on-device (no necesita conexión al servidor).
  static bool isLocalModel(AIModel model) =>
      model == AIModel.qwen3_2b || model == AIModel.qwen3_4b;

  static const String kLocalSystemPrompt = 
      "Eres Sphxric, el asistente de IA on-device. Eres rápido, conciso y respondes desde el hardware local.";
  static const String kRemoteSystemPrompt = 
      "Eres Sphxric, el asistente avanzado en la nube con acceso a modelos premium.";

  void setModel(AIModel model) {
    _currentModel = model;
  }

  Future<String> sendMessage({
    required String sessionId,
    required String prompt,
    File? attachedFile,
    AIModel? specificModel,
    bool? useSearch,
    void Function(String token)? onLocalToken,
  }) async {
    final modelToUse = specificModel ?? _currentModel;

    // ── Inferencia local (Qwen on-device) ────────────────────────────────────
    if (ChatApiService.isLocalModel(modelToUse)) {
      return await LocalInferenceService.instance.generate(
        apiValue: modelToUse.apiValue,
        prompt: prompt,
        systemPrompt: kLocalSystemPrompt,
        imageFile: attachedFile,
        onToken: onLocalToken,
      );
    }

    // ── Inferencia remota (API) ───────────────────────────────────────────────
    final Uri uri = Uri.parse('$_baseUrl/chat/');
    final searchToUse = useSearch ?? _useSearch;

    String? fileBase64;
    String? fileMimeType;
    String? imageBase64;
    String? imageMimeType;

    if (attachedFile != null) {
      final fileBytes = await attachedFile.readAsBytes();
      final encodedData = base64Encode(fileBytes);
      final mimeType = lookupMimeType(attachedFile.path);

      if (mimeType != null && mimeType.startsWith('image/')) {
        imageBase64 = encodedData;
        imageMimeType = mimeType;
      } else {
        fileBase64 = encodedData;
        fileMimeType = mimeType;
      }
    }

    final body = jsonEncode({
      'session_id': sessionId,
      'prompt': "$kRemoteSystemPrompt $prompt",
      'model': modelToUse.apiValue,
      'use_search': searchToUse,
      'image_base64': imageBase64,
      'image_mime_type': imageMimeType,
      'file_base64': fileBase64,
      'file_mime_type': fileMimeType,
    });

    try {
      print("📡 Conectando a: $uri con modelo ${modelToUse.displayName}");

      final timeoutDuration = (modelToUse == AIModel.gpt5High || modelToUse == AIModel.gemini30Preview)
          ? const Duration(seconds: 200)
          : const Duration(seconds: 60);

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: body,
      ).timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final responseBody = jsonDecode(utf8.decode(response.bodyBytes));
        return responseBody['reply'] ?? 'Sin respuesta';
      } else {
        // Intento de parsear error del backend
        String msg = 'Error desconocido';
        try {
          final errorBody = jsonDecode(utf8.decode(response.bodyBytes));
          msg = errorBody['detail'] ?? msg;
        } catch (_) {
          msg = "Status ${response.statusCode}";
        }
        throw Exception(msg);
      }
    } catch (e) {
      print("❌ Error API: $e");
      // Mensaje amigable para SocketException
      if (e.toString().contains("SocketException")) {
        throw Exception("No se pudo conectar al servidor. Asegúrate de que Docker esté corriendo y el puerto 8005 sea accesible.");
      }
      rethrow;
    }
  }
}

class ChatApiServiceSingleton {
  static final ChatApiServiceSingleton _instance = ChatApiServiceSingleton._internal();
  factory ChatApiServiceSingleton() => _instance;
  ChatApiServiceSingleton._internal();
  final ChatApiService service = ChatApiService();
}
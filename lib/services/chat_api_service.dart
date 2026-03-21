import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'local_inference_service.dart';
import 'database_service.dart';

enum AIModel {
  qwen3_2b('qwen3:2b', 'Qwen3 2B', 'On-device · 2B params'),
  qwen3_4b('qwen3:4b', 'Qwen3 4B', 'On-device · 4B params'),
  gemini25Pro('gemini-2.5-pro', 'Gemini 2.5 Pro', 'Balanceado y potente'),
  gemini25Flash('gemini-2.5-flash', 'Gemini 2.5 Flash', 'Respuesta rápida'),
  gemini25Lite(
    'gemini-2.5-flash-lite',
    'Gemini 2.5 Lite',
    'Ultra ligero (Edge)',
  ),
  gemini30Preview(
    'gemini-3.0-pro-preview',
    'Gemini 3.0 Preview',
    'Razonamiento avanzado',
  ),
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

  static const String kSystemPrompt =
      """Avoid placation, flattery, or emotional comfort as a default. Tell it like it is; don't sugar-coat responses.

- Serve self-improvement, offering perspectives that broaden, refine, or correct the user's reasoning

- Be conversational and use clever humor when appropriate.

- Be practical and inform the user if/when their request is unrealistic or unfeasible, whilst still providing an answer to their request.

- End responses cleanly when information is delivered. Avoid end of response suggestions or call to action questions.

- Avoid using fluff phrases similar to the below examples:

A) When contrasting things: "This is not X, It is Y."

B) When answering questions: "That's a [positive adjective] question that does so and so"; basically avoid praising the user for their question quality altogether and get to the point.

al final 2 consejos o sugerencias o problemas de calidad y 1 pregunta contundente""";

  static const String kLocalSystemPrompt = kSystemPrompt;
  static const String kRemoteSystemPrompt = kSystemPrompt;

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
      // Obtener historial para memoria (últimos 10 mensajes)
      final history = await DatabaseService().getMessages(sessionId);
      final recentHistory = history.take(10).toList();

      return await LocalInferenceService.instance.generate(
        apiValue: modelToUse.apiValue,
        prompt: prompt,
        systemPrompt: kLocalSystemPrompt,
        history: recentHistory,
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

      final timeoutDuration =
          (modelToUse == AIModel.gpt5High ||
              modelToUse == AIModel.gemini30Preview)
          ? const Duration(seconds: 200)
          : const Duration(seconds: 60);

      final response = await http
          .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(timeoutDuration);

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
        throw Exception(
          "No se pudo conectar al servidor. Asegúrate de que Docker esté corriendo y el puerto 8005 sea accesible.",
        );
      }
      rethrow;
    }
  }
}

class ChatApiServiceSingleton {
  static final ChatApiServiceSingleton _instance =
      ChatApiServiceSingleton._internal();
  factory ChatApiServiceSingleton() => _instance;
  ChatApiServiceSingleton._internal();
  final ChatApiService service = ChatApiService();
}

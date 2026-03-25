import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'package:uuid/uuid.dart';
import 'local_inference_service.dart';
import 'database_service.dart';

enum AIModel {
  qwen3_2b('qwen3:2b', 'Qwen3 2B', 'On-device · 2B params'),
  qwen3_4b('qwen3:4b', 'Qwen3 4B', 'On-device · 4B params'),
  gemini31Pro('gemini-3.1-pro', 'Gemini 3.1 Pro', 'Balanceado / Alta capacidad'),
  gemini3Flash('gemini-3-flash', 'Gemini 3 Flash', 'Rápido / Económico'),
  gemini31FlashLite(
    'gemini-3.1-flash-lite',
    'Gemini 3.1 Flash Lite',
    'Ultra baja latencia',
  ),
  gpt54Mini('gpt-5.4-mini', 'GPT-5.4 Mini', 'Razonamiento bajo'),
  gpt54Medium('gpt-5.4-medium', 'GPT-5.4 Medium', 'Razonamiento medio'),
  gpt54High('gpt-5.4-high', 'GPT-5.4 High', 'Razonamiento alto'),
  claudeSonnet46('claude-sonnet-4-6', 'Claude Sonnet 4.6', 'Balanceado'),
  claudeHaiku45('claude-haiku-4-5', 'Claude Haiku 4.5', 'Rápido / Económico');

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

  AIModel _currentModel = AIModel.gemini31Pro;
  bool _useSearch = false;

  // Token de autenticación opcional (POST /api/v1/auth/login)
  String? _authToken;

  AIModel get currentModel => _currentModel;

  void setAuthToken(String? token) => _authToken = token;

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

  Map<String, String> _buildHeaders({String? requestId}) {
    return {
      'Content-Type': 'application/json',
      'X-Request-ID': requestId ?? const Uuid().v4(),
      if (_authToken != null) 'Authorization': 'Bearer $_authToken',
    };
  }

  Future<String> sendMessage({
    required String sessionId,
    required String prompt,
    File? attachedFile,
    AIModel? specificModel,
    bool? useSearch,
    void Function(String token)? onToken,
  }) async {
    final modelToUse = specificModel ?? _currentModel;

    // ── Inferencia local (Qwen on-device) ────────────────────────────────────
    if (ChatApiService.isLocalModel(modelToUse)) {
      final history = await DatabaseService().getMessages(sessionId);
      final recentHistory = history.take(10).toList();

      return await LocalInferenceService.instance.generate(
        apiValue: modelToUse.apiValue,
        prompt: prompt,
        systemPrompt: kLocalSystemPrompt,
        history: recentHistory,
        imageFile: attachedFile,
        onToken: onToken,
      );
    }

    // ── Inferencia remota (SSE streaming) ────────────────────────────────────
    final Uri streamUri = Uri.parse('$_baseUrl/chat/stream');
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
      print("📡 Conectando a: $streamUri con modelo ${modelToUse.displayName}");

      final timeoutDuration = modelToUse == AIModel.gpt54High
          ? const Duration(seconds: 200)
          : const Duration(seconds: 90);

      final requestId = const Uuid().v4();
      final request = http.Request('POST', streamUri)
        ..headers.addAll(_buildHeaders(requestId: requestId))
        ..body = body;

      final client = http.Client();
      try {
        final streamedResponse =
            await client.send(request).timeout(timeoutDuration);

        if (streamedResponse.statusCode != 200) {
          final rawBody =
              await streamedResponse.stream.bytesToString();
          String msg = 'Error desconocido (${streamedResponse.statusCode})';
          try {
            final errorBody = jsonDecode(rawBody);
            msg = errorBody['detail'] ?? msg;
          } catch (_) {}
          throw Exception(msg);
        }

        final StringBuffer lineBuffer = StringBuffer();
        final StringBuffer fullReply = StringBuffer();

        await for (final chunk
            in streamedResponse.stream.transform(utf8.decoder)) {
          lineBuffer.write(chunk);
          final content = lineBuffer.toString();
          final lines = content.split('\n');

          // Keep potential incomplete last line in buffer
          lineBuffer.clear();
          if (!content.endsWith('\n')) {
            lineBuffer.write(lines.removeLast());
          }

          for (final line in lines) {
            final trimmed = line.trim();
            if (!trimmed.startsWith('data: ')) continue;
            final payload = trimmed.substring(6);
            if (payload == '[DONE]') break;
            try {
              final json = jsonDecode(payload) as Map<String, dynamic>;
              if (json['error'] != null) {
                throw Exception(json['error'].toString());
              }
              final delta = json['delta'] as String? ?? '';
              if (delta.isNotEmpty) {
                onToken?.call(delta);
                fullReply.write(delta);
              }
            } catch (e) {
              if (e is Exception) rethrow;
              // Ignore JSON parse errors on incomplete chunks
            }
          }
        }

        final result = fullReply.toString();
        return result.isEmpty ? 'Sin respuesta' : result;
      } finally {
        client.close();
      }
    } catch (e) {
      print("❌ Error API: $e");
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

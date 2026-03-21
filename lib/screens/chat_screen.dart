import 'dart:io';
import 'package:flutter/material.dart';
import 'package:dash_chat_2/dash_chat_2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../services/chat_api_service.dart';
import '../services/database_service.dart';
import '../services/local_inference_service.dart';
import '../models/chat_session.dart';
import 'model_download_sheet.dart' show ModelNotFoundSheet;

class ChatScreen extends StatefulWidget {
  final ChatSession? existingSession;
  final String? initialProjectId; // Nuevo parámetro

  const ChatScreen({super.key, this.existingSession, this.initialProjectId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatApiService _chatService = ChatApiServiceSingleton().service;
  final DatabaseService _dbService = DatabaseService();

  late String _sessionId;

  AIModel _currentModel = AIModel.gemini25Pro;
  bool _isWebSearchEnabled = false;
  bool _isLoading = false;

  final ChatUser _currentUser = ChatUser(id: '1', firstName: 'Tú');
  final ChatUser _botUser = ChatUser(id: '2', firstName: 'Sphxric');

  List<ChatMessage> _messages = [];
  final List<ChatUser> _typingUsers = [];

  File? _attachment;
  final Map<String, File?> _messageAttachments = {};
  final Map<String, AIModel> _messageModels = {};

  @override
  void initState() {
    super.initState();
    _currentModel = _chatService.currentModel;
    if (_currentModel.apiValue.contains('gpt') || _currentModel.apiValue.contains('qwen')) {
      _isWebSearchEnabled = false;
    }
    _initializeSession();
  }

  void _initializeSession() async {
    if (widget.existingSession != null) {
      _sessionId = widget.existingSession!.id;
      // Restaurar el modelo inicial si existe en la sesión para mantener consistencia (opcional)
      // pero por ahora respetamos el global del servicio.
      await _loadMessages();
    } else {
      _sessionId = const Uuid().v4();
      // No guardamos la sesión todavía en DB hasta el primer mensaje para evitar chats vacíos
    }
  }

  Future<void> _loadMessages() async {
    final messages = await _dbService.getMessages(_sessionId);
    setState(() {
      _messages = messages.map((msg) => ChatMessage(
        user: msg['isBot'] == 1 ? _botUser : _currentUser,
        createdAt: DateTime.parse(msg['timestamp']),
        text: msg['content'],
      )).toList();
    });
  }

  Future<void> _saveSession(String title) async {
    await _dbService.saveSession(ChatSession(
      id: _sessionId,
      title: title,
      lastMessage: _messages.isNotEmpty ? _messages.first.text : '',
      timestamp: DateTime.now(),
      // Guardamos el projectId y el modelo inicial
      projectId: widget.existingSession?.projectId ?? widget.initialProjectId,
      initialModel: widget.existingSession?.initialModel ?? _currentModel.apiValue,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF161616),
      extendBodyBehindAppBar: true,
      appBar: _buildMinimalistAppBar(),
      body: Column(
        children: [
          SizedBox(height: MediaQuery.of(context).padding.top + kToolbarHeight),
          Expanded(child: _buildChatList()),
          if (_attachment != null) _buildAttachmentPreview(),
          _buildInputArea(),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildMinimalistAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFF1C1C1C),
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF393939), width: 0.5)),
        ),
      ),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFFC6C6C6)),
        onPressed: () => Navigator.pop(context),
      ),
      title: GestureDetector(
        onTap: _showModelSelectorSheet,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF262626),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF393939)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_getModelIcon(_currentModel), size: 15, color: _getModelColor(_currentModel)),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sphxric',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFFF4F4F4), height: 1),
                  ),
                  Text(
                    _currentModel.displayName,
                    style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF8D8D8D), height: 1.3),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Color(0xFF6F6F6F)),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF8D8D8D)),
          onPressed: _showOptions,
        ),
      ],
    );
  }

  void _showModelSelectorSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1C),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          children: [
            Center(
              child: Container(
                width: 36, height: 3,
                margin: const EdgeInsets.only(bottom: 16, top: 10),
                decoration: BoxDecoration(color: const Color(0xFF525252), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Text("Modelo", style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontWeight: FontWeight.w600, fontSize: 16)),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: AIModel.values.map((model) => _buildModelTile(model)).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModelTile(AIModel model) {
    final isSelected = _currentModel == model;
    final isLocal = ChatApiService.isLocalModel(model);

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        onTap: () async {
          Navigator.pop(context); // cierra el selector primero

          if (isLocal) {
            final available = await LocalInferenceService.instance.isAvailable(model.apiValue);
            if (!available && mounted) {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => ModelNotFoundSheet(
                  modelApiValue: model.apiValue,
                  modelDisplayName: model.displayName,
                  onModelFound: () => setState(() {
                    _currentModel = model;
                    _chatService.setModel(model);
                    _isWebSearchEnabled = false;
                  }),
                ),
              );
              return;
            }
          }

          setState(() {
            _currentModel = model;
            _chatService.setModel(model);
            if (model.apiValue.contains('gpt') || model.apiValue.contains('qwen')) {
              _isWebSearchEnabled = false;
            }
          });
        },
        leading: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFF393939),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(_getModelIcon(model), color: _getModelColor(model), size: 18),
        ),
        title: Row(
          children: [
            Text(
              model.displayName,
              style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontSize: 14, fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400),
            ),
            if (isLocal) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF2A1F3D),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFA56EFF).withOpacity(0.4), width: 0.5),
                ),
                child: Text('on-device', style: GoogleFonts.inter(color: const Color(0xFFA56EFF), fontSize: 9, fontWeight: FontWeight.w500)),
              ),
            ],
          ],
        ),
        subtitle: Text(model.description, style: GoogleFonts.inter(color: const Color(0xFF8D8D8D), fontSize: 12)),
        trailing: isSelected ? const Icon(Icons.check_rounded, color: Color(0xFF4589FF), size: 20) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        tileColor: isSelected ? const Color(0xFF262626) : Colors.transparent,
      ),
    );
  }

  Widget _buildChatList() {
    return DashChat(
      currentUser: _currentUser,
      onSend: (msg) {},
      messages: _messages,
      typingUsers: _typingUsers,
      messageOptions: MessageOptions(
          showTime: true,
          containerColor: const Color(0xFF262626),
          currentUserContainerColor: const Color(0xFF393939),
          textColor: const Color(0xFFC6C6C6),
          currentUserTextColor: const Color(0xFFF4F4F4),
          messagePadding: const EdgeInsets.all(14),
          borderRadius: 8,
          messageRowBuilder: (msg, prev, next, isAfterDate, isBeforeDate) {
            return _customMessageBuilder(msg);
          }
      ),
      // CORRECCIÓN DEFINITIVA INPUT: readOnly oculta el toolbar nativo de DashChat
      readOnly: true,
    );
  }

  Widget _customMessageBuilder(ChatMessage msg) {
    final isUser = msg.user.id == _currentUser.id;
    final usedModel = _messageModels[msg.createdAt.millisecondsSinceEpoch.toString()];

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF393939) : const Color(0xFF262626),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF525252), width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser && usedModel != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(_getModelIcon(usedModel), size: 11, color: _getModelColor(usedModel)),
                    const SizedBox(width: 5),
                    Text(
                      usedModel.displayName,
                      style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF8D8D8D), fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            isUser
                ? Text(msg.text, style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontSize: 15, height: 1.4))
                : MarkdownBody(
              data: msg.text,
              selectable: true,
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                p: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 15, height: 1.5),
                code: GoogleFonts.jetBrainsMono(backgroundColor: const Color(0xFF1C1C1C), color: const Color(0xFF78A9FF)),
                codeblockDecoration: BoxDecoration(color: const Color(0xFF1C1C1C), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('HH:mm').format(msg.createdAt),
              style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF525252)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputArea() {
    final TextEditingController _textController = TextEditingController();
    final isNoSearch = _currentModel.apiValue.contains('gpt') || _currentModel.apiValue.contains('qwen');

    return Container(
      padding: const EdgeInsets.only(left: 12, right: 12, top: 10, bottom: 20),
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1C),
        border: Border(top: BorderSide(color: Color(0xFF393939), width: 0.5)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: isNoSearch ? "Sin búsqueda web" : "Búsqueda Web",
            child: IconButton(
              icon: Icon(
                Icons.public,
                color: isNoSearch
                    ? const Color(0xFF393939)
                    : (_isWebSearchEnabled ? const Color(0xFF4589FF) : const Color(0xFF525252)),
                size: 20,
              ),
              onPressed: isNoSearch ? () {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: const Text("Búsqueda web no disponible en este modelo."),
                  backgroundColor: const Color(0xFF262626),
                  behavior: SnackBarBehavior.floating,
                ));
              } : () {
                setState(() => _isWebSearchEnabled = !_isWebSearchEnabled);
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(_isWebSearchEnabled ? "Búsqueda web activada" : "Modo offline"),
                  backgroundColor: const Color(0xFF262626),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  duration: const Duration(milliseconds: 1500),
                  margin: const EdgeInsets.only(bottom: 90, left: 20, right: 20),
                ));
              },
            ),
          ),

          IconButton(
            icon: const Icon(Icons.attach_file_rounded, color: Color(0xFF525252), size: 20),
            onPressed: _showAttachmentOptions,
          ),

          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF262626),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF393939)),
              ),
              child: TextField(
                controller: _textController,
                style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontSize: 15),
                decoration: InputDecoration(
                  hintText: "Mensaje...",
                  hintStyle: GoogleFonts.inter(color: const Color(0xFF525252), fontSize: 15),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (val) {
                  if (val.trim().isNotEmpty) {
                    _handleSend(val);
                    _textController.clear();
                  }
                },
              ),
            ),
          ),

          const SizedBox(width: 8),

          GestureDetector(
            onTap: () {
              if (_textController.text.trim().isNotEmpty) {
                _handleSend(_textController.text);
                _textController.clear();
              }
            },
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF4589FF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: _isLoading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSend(String text) async {
    if (_messages.isEmpty) await _saveSession(text.length > 25 ? '${text.substring(0,25)}...' : text);

    final userMsg = ChatMessage(
      user: _currentUser,
      createdAt: DateTime.now(),
      text: text,
    );

    final tempAttachment = _attachment;
    final msgId = userMsg.createdAt.millisecondsSinceEpoch.toString();
    if(tempAttachment != null) _messageAttachments[msgId] = tempAttachment;

    setState(() {
      _messages.insert(0, userMsg);
      _typingUsers.add(_botUser);
      _isLoading = true;
      _attachment = null;
    });

    try {
      await _dbService.saveMessage(
          sessionId: _sessionId,
          content: text,
          isBot: false,
          timestamp: userMsg.createdAt,
          attachmentPath: tempAttachment?.path
      );

      // Creamos el mensaje del bot VACÍO primero para ir llenándolo (Streaming)
      final botMsg = ChatMessage(
        user: _botUser,
        createdAt: DateTime.now(),
        text: "", // Empezamos vacío
      );
      
      final botMsgId = botMsg.createdAt.millisecondsSinceEpoch.toString();
      _messageModels[botMsgId] = _currentModel;

      setState(() {
        _messages.insert(0, botMsg);
      });

      final reply = await _chatService.sendMessage(
        sessionId: _sessionId,
        prompt: text,
        attachedFile: tempAttachment,
        specificModel: _currentModel,
        useSearch: _isWebSearchEnabled,
        onLocalToken: (token) {
          // Actualización en tiempo real
          setState(() {
            // Buscamos el mensaje en la lista y lo actualizamos
            final index = _messages.indexWhere((m) => 
                m.user.id == _botUser.id && 
                m.createdAt == botMsg.createdAt);
            if (index != -1) {
              final updatedText = _messages[index].text + token;
              _messages[index] = ChatMessage(
                user: _botUser,
                createdAt: botMsg.createdAt,
                text: updatedText,
              );
            }
          });
        },
      );

      // Al final, guardamos la respuesta completa en DB
      await _dbService.saveMessage(
          sessionId: _sessionId,
          content: reply.trim(),
          isBot: true,
          timestamp: botMsg.createdAt
      );

    } catch (e) {
      if (mounted) {
        setState(() => _messages.insert(0, ChatMessage(
            user: _botUser, createdAt: DateTime.now(), text: "Error: $e"
        )));
      }
    } finally {
      if (mounted) {
        setState(() {
          _typingUsers.remove(_botUser);
          _isLoading = false;
        });
      }
    }
  }

  // UI Helpers (Attachment preview, options, models, colors...)
  // [Mantenemos el resto de métodos auxiliares iguales al anterior]
  // ... (Attachment, Colors, Icons) ...

  // Incluyo estos métodos base para que el código esté completo y no tengas que copiar pegar del anterior
  Widget _buildAttachmentPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFF1C1C1C),
      child: Row(
        children: [
          const Icon(Icons.attach_file_rounded, color: Color(0xFF4589FF), size: 15),
          const SizedBox(width: 8),
          Expanded(child: Text(_attachment!.path.split('/').last, style: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 12))),
          IconButton(icon: const Icon(Icons.close_rounded, size: 15, color: Color(0xFF6F6F6F)), onPressed: () => setState(() => _attachment = null))
        ],
      ),
    );
  }

  void _showAttachmentOptions() {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF1C1C1C), builder: (ctx) {
      return Wrap(children: [
        ListTile(
          leading: const Icon(Icons.image_outlined, color: Color(0xFF8D8D8D)),
          title: Text('Galería', style: GoogleFonts.inter(color: const Color(0xFFC6C6C6))),
          onTap: () { Navigator.pop(ctx); _pickImage(); },
        ),
        ListTile(
          leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF8D8D8D)),
          title: Text('Cámara', style: GoogleFonts.inter(color: const Color(0xFFC6C6C6))),
          onTap: () { Navigator.pop(ctx); _pickImage(source: ImageSource.camera); },
        ),
        ListTile(
          leading: const Icon(Icons.insert_drive_file_outlined, color: Color(0xFF8D8D8D)),
          title: Text('Archivo', style: GoogleFonts.inter(color: const Color(0xFFC6C6C6))),
          onTap: () { Navigator.pop(ctx); _pickFile(); },
        ),
      ]);
    });
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    final res = await ImagePicker().pickImage(source: source);
    if(res != null) setState(() => _attachment = File(res.path));
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles();
    if(res != null && res.files.single.path != null) setState(() => _attachment = File(res.files.single.path!));
  }

  void _showOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF5252), size: 20),
              title: Text("Limpiar Chat", style: GoogleFonts.inter(color: const Color(0xFFC6C6C6))),
              onTap: () async {
                Navigator.pop(context);
                setState(() => _messages.clear());
                await _dbService.deleteMessages(_sessionId);
              },
            )
          ],
        ),
      ),
    );
  }

  IconData _getModelIcon(AIModel model) {
    if (model.apiValue.contains('qwen')) return Icons.memory_rounded;
    if (model.apiValue.contains('gpt')) return Icons.bolt_rounded;
    if (model.apiValue.contains('flash')) return Icons.flash_on_rounded;
    if (model.apiValue.contains('lite')) return Icons.speed_rounded;
    if (model.apiValue.contains('preview')) return Icons.science_rounded;
    return Icons.auto_awesome_rounded;
  }

  Color _getModelColor(AIModel model) {
    if (model.apiValue.contains('qwen')) return const Color(0xFFA56EFF);
    if (model.apiValue.contains('gpt')) return const Color(0xFF42BE65);
    return const Color(0xFF4589FF);
  }
}
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:dash_chat_2/dash_chat_2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../services/chat_api_service.dart';
import '../services/database_service.dart';
import '../models/chat_session.dart';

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
  final ChatUser _botUser = ChatUser(id: '2', firstName: 'Clara');

  List<ChatMessage> _messages = [];
  final List<ChatUser> _typingUsers = [];

  File? _attachment;
  final Map<String, File?> _messageAttachments = {};
  final Map<String, AIModel> _messageModels = {};

  @override
  void initState() {
    super.initState();
    _currentModel = _chatService.currentModel;
    if (_currentModel.apiValue.contains('gpt')) {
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
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _buildMinimalistAppBar(),
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _getModelColor(_currentModel).withOpacity(0.15),
                    Colors.black,
                    Colors.black,
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),
          ),

          Column(
            children: [
              SizedBox(height: MediaQuery.of(context).padding.top + kToolbarHeight),
              Expanded(child: _buildChatList()),
              if (_attachment != null) _buildAttachmentPreview(),
              _buildInputArea(),
            ],
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildMinimalistAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(color: Colors.black.withOpacity(0.2)),
        ),
      ),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Colors.white70),
        onPressed: () => Navigator.pop(context),
      ),
      title: GestureDetector(
        onTap: _showModelSelectorSheet,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_getModelIcon(_currentModel), size: 16, color: _getModelColor(_currentModel)),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Clara AI',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, height: 1),
                  ),
                  Text(
                    _currentModel.displayName,
                    style: GoogleFonts.inter(fontSize: 10, color: Colors.white70, height: 1.2),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Colors.white54),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
          onPressed: _showOptions,
        ),
      ],
    );
  }

  void _showModelSelectorSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121212),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20, top: 10),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Text("Seleccionar Modelo", style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 20),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () {
          setState(() {
            _currentModel = model;
            _chatService.setModel(model);
            if (model.apiValue.contains('gpt')) {
              _isWebSearchEnabled = false;
            }
          });
          Navigator.pop(context);
        },
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _getModelColor(model).withOpacity(0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(_getModelIcon(model), color: _getModelColor(model), size: 22),
        ),
        title: Text(model.displayName, style: GoogleFonts.inter(color: Colors.white, fontSize: 15, fontWeight: isSelected ? FontWeight.bold : FontWeight.w500)),
        subtitle: Text(model.description, style: GoogleFonts.inter(color: Colors.white54, fontSize: 12)),
        trailing: isSelected ? Icon(Icons.check_circle_rounded, color: _getModelColor(model), size: 24) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        tileColor: isSelected ? Colors.white.withOpacity(0.08) : Colors.transparent,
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
          containerColor: const Color(0xFF1E1E1E),
          currentUserContainerColor: const Color(0xFF2563EB),
          textColor: Colors.white,
          currentUserTextColor: Colors.white,
          messagePadding: const EdgeInsets.all(14),
          borderRadius: 18,
          messageRowBuilder: (msg, prev, next, isAfterDate, isBeforeDate) {
            return _customMessageBuilder(msg);
          }
      ),
      // CORRECCIÓN DEFINITIVA INPUT: inputDisabled + propiedades en zero
      inputOptions: const InputOptions(
        inputDisabled: true, // Esto oculta el botón de enviar y deshabilita la lógica interna
        alwaysShowSend: false,
        inputToolbarMargin: EdgeInsets.zero,
        inputToolbarPadding: EdgeInsets.zero,
        inputTextStyle: TextStyle(height: 0),
      ),
    );
  }

  Widget _customMessageBuilder(ChatMessage msg) {
    final isUser = msg.user.id == _currentUser.id;
    final usedModel = _messageModels[msg.createdAt.millisecondsSinceEpoch.toString()];

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUser ? _getModelColor(_currentModel).withOpacity(0.8) : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: isUser ? const Radius.circular(20) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(20),
          ),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 4, offset: const Offset(0, 2))
          ],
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
                    const SizedBox(width: 6),
                    Text(
                      usedModel.displayName,
                      style: GoogleFonts.inter(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            isUser
                ? Text(msg.text, style: GoogleFonts.inter(color: Colors.white, fontSize: 15, height: 1.4))
                : MarkdownBody(
              data: msg.text,
              selectable: true,
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                p: GoogleFonts.inter(color: Colors.white, fontSize: 15, height: 1.5),
                code: GoogleFonts.jetBrainsMono(backgroundColor: Colors.black54, color: const Color(0xFF60A5FA)),
                codeblockDecoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('HH:mm').format(msg.createdAt),
              style: GoogleFonts.inter(fontSize: 10, color: Colors.white38),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputArea() {
    final TextEditingController _textController = TextEditingController();
    final isGpt = _currentModel.apiValue.contains('gpt');

    return Container(
      padding: const EdgeInsets.only(left: 12, right: 12, top: 12, bottom: 24),
      decoration: BoxDecoration(
          color: Colors.black,
          border: Border(top: BorderSide(color: Colors.white.withOpacity(0.1))),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 10, offset: const Offset(0, -5))
          ]
      ),
      child: Row(
        children: [
          Tooltip(
            message: isGpt ? "No disponible en GPT" : "Búsqueda Web",
            child: IconButton(
              icon: AnimatedContainer(
                duration: 300.ms,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _isWebSearchEnabled
                      ? const Color(0xFF10B981).withOpacity(0.2)
                      : (isGpt ? Colors.white.withOpacity(0.05) : Colors.transparent),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                    Icons.public,
                    color: isGpt
                        ? Colors.grey.withOpacity(0.3)
                        : (_isWebSearchEnabled ? const Color(0xFF10B981) : Colors.white38),
                    size: 22
                ),
              ),
              onPressed: isGpt ? () {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: const Text("La búsqueda web no está soportada en modelos GPT."),
                  backgroundColor: Colors.grey[900],
                  behavior: SnackBarBehavior.floating,
                ));
              } : () {
                setState(() => _isWebSearchEnabled = !_isWebSearchEnabled);

                final msg = _isWebSearchEnabled ? "Web Search Active 🌍" : "Offline Mode 📴";
                final color = _isWebSearchEnabled ? const Color(0xFF10B981) : Colors.grey;

                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Row(
                    children: [
                      Icon(_isWebSearchEnabled ? Icons.wifi : Icons.wifi_off, color: Colors.white, size: 18),
                      const SizedBox(width: 10),
                      Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  backgroundColor: color.withOpacity(0.9),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  duration: const Duration(milliseconds: 1500),
                  margin: const EdgeInsets.only(bottom: 100, left: 20, right: 20),
                ));
              },
            ),
          ),

          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white54),
            onPressed: _showAttachmentOptions,
          ),

          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white10),
              ),
              child: TextField(
                controller: _textController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: "Escribe un mensaje...",
                  hintStyle: TextStyle(color: Colors.white38),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (val) {
                  if(val.trim().isNotEmpty) {
                    _handleSend(val);
                    _textController.clear();
                  }
                },
              ),
            ),
          ),

          const SizedBox(width: 10),

          GestureDetector(
            onTap: () {
              if(_textController.text.trim().isNotEmpty) {
                _handleSend(_textController.text);
                _textController.clear();
              }
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: _getModelColor(_currentModel),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: _getModelColor(_currentModel).withOpacity(0.4), blurRadius: 8)
                  ]
              ),
              child: _isLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 20),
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

      final reply = await _chatService.sendMessage(
        sessionId: _sessionId,
        prompt: text,
        attachedFile: tempAttachment,
        specificModel: _currentModel,
        useSearch: _isWebSearchEnabled,
      );

      final botMsg = ChatMessage(
        user: _botUser,
        createdAt: DateTime.now(),
        text: reply,
      );

      _messageModels[botMsg.createdAt.millisecondsSinceEpoch.toString()] = _currentModel;

      setState(() => _messages.insert(0, botMsg));

      await _dbService.saveMessage(
          sessionId: _sessionId,
          content: reply,
          isBot: true,
          timestamp: botMsg.createdAt
      );

    } catch (e) {
      setState(() => _messages.insert(0, ChatMessage(
          user: _botUser, createdAt: DateTime.now(), text: "Error: $e"
      )));
    } finally {
      setState(() {
        _typingUsers.remove(_botUser);
        _isLoading = false;
      });
    }
  }

  // UI Helpers (Attachment preview, options, models, colors...)
  // [Mantenemos el resto de métodos auxiliares iguales al anterior]
  // ... (Attachment, Colors, Icons) ...

  // Incluyo estos métodos base para que el código esté completo y no tengas que copiar pegar del anterior
  Widget _buildAttachmentPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.black,
      child: Row(
        children: [
          const Icon(Icons.attachment, color: Color(0xFF3B82F6), size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(_attachment!.path.split('/').last, style: const TextStyle(color: Colors.white70, fontSize: 12))),
          IconButton(icon: const Icon(Icons.close, size: 16, color: Colors.red), onPressed: () => setState(() => _attachment = null))
        ],
      ),
    );
  }

  void _showAttachmentOptions() {
    showModalBottomSheet(context: context, backgroundColor: const Color(0xFF121212), builder: (ctx) {
      return Wrap(children: [
        ListTile(leading: const Icon(Icons.image, color: Colors.blue), title: const Text('Galería', style: TextStyle(color: Colors.white)), onTap: () { Navigator.pop(ctx); _pickImage(); }),
        ListTile(leading: const Icon(Icons.camera_alt, color: Colors.blue), title: const Text('Cámara', style: TextStyle(color: Colors.white)), onTap: () { Navigator.pop(ctx); _pickImage(source: ImageSource.camera); }),
        ListTile(leading: const Icon(Icons.insert_drive_file, color: Colors.purple), title: const Text('Archivo', style: TextStyle(color: Colors.white)), onTap: () { Navigator.pop(ctx); _pickFile(); }),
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
        backgroundColor: const Color(0xFF1A1A1A),
        builder: (context) => Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text("Limpiar Chat", style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(context);
                  setState(() => _messages.clear());
                  await _dbService.deleteMessages(_sessionId);
                },
              )
            ],
          ),
        )
    );
  }

  IconData _getModelIcon(AIModel model) {
    if (model.apiValue.contains('gpt')) return Icons.bolt_rounded;
    if (model.apiValue.contains('flash')) return Icons.flash_on_rounded;
    if (model.apiValue.contains('lite')) return Icons.speed_rounded;
    if (model.apiValue.contains('preview')) return Icons.science_rounded;
    return Icons.auto_awesome_rounded;
  }

  Color _getModelColor(AIModel model) {
    if (model.apiValue.contains('gpt')) return const Color(0xFF10B981);
    if (model.apiValue.contains('preview')) return const Color(0xFFD946EF);
    if (model.apiValue.contains('flash')) return const Color(0xFFF59E0B);
    if (model.apiValue.contains('lite')) return const Color(0xFFF97316);
    return const Color(0xFF3B82F6);
  }
}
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
  final String? initialProjectId;

  const ChatScreen({super.key, this.existingSession, this.initialProjectId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatApiService _chatService = ChatApiServiceSingleton().service;
  final DatabaseService _dbService = DatabaseService();

  late String _sessionId;
  late final TextEditingController _inputController;

  AIModel _currentModel = AIModel.gemini31Pro;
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
    _inputController = TextEditingController();
    _currentModel = _chatService.currentModel;
    if (_currentModel.apiValue.contains('gpt') ||
        _currentModel.apiValue.contains('qwen') ||
        _currentModel.apiValue.contains('claude')) {
      _isWebSearchEnabled = false;
    }
    _initializeSession();
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _initializeSession() async {
    if (widget.existingSession != null) {
      _sessionId = widget.existingSession!.id;
      await _loadMessages();
    } else {
      _sessionId = const Uuid().v4();
    }
  }

  Future<void> _loadMessages() async {
    final messages = await _dbService.getMessages(_sessionId);
    setState(() {
      _messages = messages
          .map((msg) => ChatMessage(
                user: msg['isBot'] == 1 ? _botUser : _currentUser,
                createdAt: DateTime.parse(msg['timestamp']),
                text: msg['content'],
              ))
          .toList();
    });
  }

  Future<void> _saveSession(String title) async {
    await _dbService.saveSession(ChatSession(
      id: _sessionId,
      title: title,
      lastMessage: _messages.isNotEmpty ? _messages.first.text : '',
      timestamp: DateTime.now(),
      projectId: widget.existingSession?.projectId ?? widget.initialProjectId,
      initialModel:
          widget.existingSession?.initialModel ?? _currentModel.apiValue,
    ));
  }

  // ─── BUILD ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      extendBodyBehindAppBar: true,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          Column(
            children: [
              SizedBox(
                height: MediaQuery.of(context).padding.top + kToolbarHeight,
              ),
              Expanded(child: _buildChatList()),
              // Space placeholder for floating input island
              SizedBox(
                height: 80 +
                    (MediaQuery.of(context).padding.bottom > 0
                        ? MediaQuery.of(context).padding.bottom
                        : 16),
              ),
            ],
          ),
          // Floating attachment preview + input island
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_attachment != null) _buildAttachmentPreview(),
                _buildFloatingInputIsland(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── APP BAR ───────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFF111111),
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF151515), Color(0xFF111111)],
          ),
          border: Border(
            bottom: BorderSide(color: Color(0xFF1E1E1E), width: 0.5),
          ),
        ),
      ),
      leading: Padding(
        padding: const EdgeInsets.all(9),
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1C),
              shape: BoxShape.circle,
              border:
                  Border.all(color: const Color(0xFF282828), width: 0.5),
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 15,
              color: Color(0xFF888888),
            ),
          ),
        ),
      ),
      title: GestureDetector(
        onTap: _showModelSelectorSheet,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(28),
            border:
                Border.all(color: const Color(0xFF252525), width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color:
                      _getModelColor(_currentModel).withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getModelIcon(_currentModel),
                  size: 12,
                  color: _getModelColor(_currentModel),
                ),
              ),
              const SizedBox(width: 9),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Sphxric',
                    style: GoogleFonts.sora(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFEFEFEF),
                      height: 1,
                    ),
                  ),
                  Text(
                    _currentModel.displayName,
                    style: GoogleFonts.dmSans(
                      fontSize: 10,
                      color: const Color(0xFF555555),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: Color(0xFF444444),
              ),
            ],
          ),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.all(9),
          child: GestureDetector(
            onTap: _showOptions,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1C),
                shape: BoxShape.circle,
                border:
                    Border.all(color: const Color(0xFF282828), width: 0.5),
              ),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  Icons.more_vert_rounded,
                  color: Color(0xFF666666),
                  size: 16,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── MODEL SELECTOR SHEET ──────────────────────────────────────────────────

  void _showModelSelectorSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161616),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Column(
          children: [
            Center(
              child: Container(
                width: 32,
                height: 3,
                margin: const EdgeInsets.only(top: 12, bottom: 18),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E2E2E),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              "Seleccionar modelo",
              style: GoogleFonts.sora(
                color: const Color(0xFFEFEFEF),
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: ListView(
                children: AIModel.values
                    .map((model) => _buildModelTile(ctx, model))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModelTile(BuildContext sheetCtx, AIModel model) {
    final isSelected = _currentModel == model;
    final isLocal = ChatApiService.isLocalModel(model);
    final modelColor = _getModelColor(model);

    return GestureDetector(
      onTap: () async {
        Navigator.pop(sheetCtx);

        if (isLocal) {
          final available =
              await LocalInferenceService.instance.isAvailable(model.apiValue);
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
          if (model.apiValue.contains('gpt') ||
              model.apiValue.contains('qwen') ||
              model.apiValue.contains('claude')) {
            _isWebSearchEnabled = false;
          }
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? modelColor.withOpacity(0.07)
              : const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? modelColor.withOpacity(0.28)
                : const Color(0xFF222222),
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: modelColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(_getModelIcon(model), color: modelColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        model.displayName,
                        style: GoogleFonts.dmSans(
                          color: isSelected
                              ? const Color(0xFFEFEFEF)
                              : const Color(0xFFBBBBBB),
                          fontSize: 14,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      if (isLocal) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2A1F3D),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFA56EFF).withOpacity(0.4),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            'on-device',
                            style: GoogleFonts.dmSans(
                              color: const Color(0xFFA56EFF),
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    model.description,
                    style: GoogleFonts.dmSans(
                      color: const Color(0xFF484848),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: modelColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── CHAT LIST ─────────────────────────────────────────────────────────────

  Widget _buildChatList() {
    return DashChat(
      currentUser: _currentUser,
      onSend: (msg) {},
      messages: _messages,
      typingUsers: _typingUsers,
      messageOptions: MessageOptions(
        showTime: false,
        containerColor: const Color(0xFF1E1E1E),
        currentUserContainerColor: const Color(0xFF252525),
        textColor: const Color(0xFFA0A0A0),
        currentUserTextColor: const Color(0xFFEFEFEF),
        messagePadding: const EdgeInsets.all(14),
        borderRadius: 18,
        messageRowBuilder: (msg, prev, next, isAfterDate, isBeforeDate) {
          return _customMessageBuilder(msg);
        },
      ),
      readOnly: true,
    );
  }

  Widget _customMessageBuilder(ChatMessage msg) {
    final isUser = msg.user.id == _currentUser.id;
    final usedModel =
        _messageModels[msg.createdAt.millisecondsSinceEpoch.toString()];

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          margin: const EdgeInsets.only(top: 3, bottom: 3, left: 60, right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF212121),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(5),
            ),
            border: Border.all(color: const Color(0xFF2E2E2E), width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                msg.text,
                style: GoogleFonts.dmSans(
                  color: const Color(0xFFEAEAEA),
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                DateFormat('HH:mm').format(msg.createdAt),
                style: GoogleFonts.dmSans(
                  fontSize: 10,
                  color: const Color(0xFF3C3C3C),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Bot message
    final modelColor = usedModel != null
        ? _getModelColor(usedModel)
        : const Color(0xFF4589FF);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left accent bar
          Container(
            width: 2,
            margin: const EdgeInsets.only(left: 16, top: 4, bottom: 4, right: 10),
            decoration: BoxDecoration(
              color: modelColor.withOpacity(0.5),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(top: 3, bottom: 3, right: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (usedModel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: modelColor.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _getModelIcon(usedModel),
                              size: 10,
                              color: modelColor,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            usedModel.displayName,
                            style: GoogleFonts.dmSans(
                              fontSize: 11,
                              color: const Color(0xFF555555),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  MarkdownBody(
                    data: msg.text,
                    selectable: true,
                    styleSheet: MarkdownStyleSheet.fromTheme(
                      Theme.of(context),
                    ).copyWith(
                      p: GoogleFonts.dmSans(
                        color: const Color(0xFFA0A0A0),
                        fontSize: 15,
                        height: 1.6,
                      ),
                      code: GoogleFonts.jetBrainsMono(
                        backgroundColor: const Color(0xFF191919),
                        color: const Color(0xFF78A9FF),
                        fontSize: 13,
                      ),
                      codeblockDecoration: BoxDecoration(
                        color: const Color(0xFF191919),
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: const Color(0xFF272727)),
                      ),
                      h1: GoogleFonts.sora(
                        color: const Color(0xFFEFEFEF),
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                      h2: GoogleFonts.sora(
                        color: const Color(0xFFEFEFEF),
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                      h3: GoogleFonts.sora(
                        color: const Color(0xFFEFEFEF),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      strong: const TextStyle(
                        color: Color(0xFFDDDDDD),
                        fontWeight: FontWeight.w600,
                      ),
                      blockquote: GoogleFonts.dmSans(
                        color: const Color(0xFF777777),
                        fontSize: 14,
                      ),
                      blockquoteDecoration: const BoxDecoration(
                        border: Border(
                          left: BorderSide(color: Color(0xFF2E2E2E), width: 3),
                        ),
                      ),
                      listBullet: GoogleFonts.dmSans(
                        color: const Color(0xFF555555),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    DateFormat('HH:mm').format(msg.createdAt),
                    style: GoogleFonts.dmSans(
                      fontSize: 10,
                      color: const Color(0xFF333333),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── FLOATING INPUT ISLAND ─────────────────────────────────────────────────

  Widget _buildFloatingInputIsland() {
    final bool isNoSearch = _currentModel.apiValue.contains('gpt') ||
        _currentModel.apiValue.contains('qwen') ||
        _currentModel.apiValue.contains('claude');

    return Container(
      margin: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        MediaQuery.of(context).padding.bottom > 0
            ? MediaQuery.of(context).padding.bottom
            : 16,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: const Color(0xFF272727), width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            blurRadius: 28,
            offset: const Offset(0, 10),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: const Color(0xFF4589FF).withOpacity(0.03),
            blurRadius: 40,
            offset: const Offset(0, 0),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Attach button — circular
          _buildIslandIconButton(
            icon: Icons.add_rounded,
            color: const Color(0xFF555555),
            bgColor: const Color(0xFF242424),
            onTap: _showAttachmentOptions,
          ),
          const SizedBox(width: 4),

          // Text field
          Expanded(
            child: TextField(
              controller: _inputController,
              style: GoogleFonts.dmSans(
                color: const Color(0xFFEFEFEF),
                fontSize: 15,
                height: 1.4,
              ),
              decoration: InputDecoration(
                hintText: "Mensaje...",
                hintStyle: GoogleFonts.dmSans(
                  color: const Color(0xFF3A3A3A),
                  fontSize: 15,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    vertical: 11, horizontal: 4),
              ),
              maxLines: 5,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (val) {
                if (val.trim().isNotEmpty && !_isLoading) {
                  _handleSend(val);
                  _inputController.clear();
                }
              },
            ),
          ),
          const SizedBox(width: 4),

          // Web search pill toggle
          if (!isNoSearch)
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: _buildWebTogglePill(),
            ),

          const SizedBox(width: 4),

          // Send button — circular
          _buildSendButton(),
        ],
      ),
    );
  }

  Widget _buildIslandIconButton({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: bgColor,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }

  Widget _buildWebTogglePill() {
    return GestureDetector(
      onTap: () {
        setState(() => _isWebSearchEnabled = !_isWebSearchEnabled);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isWebSearchEnabled ? "Búsqueda web activada" : "Modo offline",
              style: GoogleFonts.dmSans(color: const Color(0xFFEFEFEF)),
            ),
            backgroundColor: const Color(0xFF1C1C1C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            duration: const Duration(milliseconds: 1400),
            margin:
                const EdgeInsets.only(bottom: 90, left: 20, right: 20),
          ),
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding:
            const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: _isWebSearchEnabled
              ? const Color(0xFF162840)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isWebSearchEnabled
                ? const Color(0xFF4589FF).withOpacity(0.5)
                : const Color(0xFF262626),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.language_rounded,
              size: 13,
              color: _isWebSearchEnabled
                  ? const Color(0xFF4589FF)
                  : const Color(0xFF404040),
            ),
            const SizedBox(width: 4),
            Text(
              "Web",
              style: GoogleFonts.dmSans(
                fontSize: 12,
                color: _isWebSearchEnabled
                    ? const Color(0xFF4589FF)
                    : const Color(0xFF404040),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSendButton() {
    return GestureDetector(
      onTap: () {
        if (_inputController.text.trim().isNotEmpty && !_isLoading) {
          _handleSend(_inputController.text);
          _inputController.clear();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: _isLoading
              ? const Color(0xFF223050)
              : const Color(0xFF4589FF),
          shape: BoxShape.circle,
          boxShadow: _isLoading
              ? []
              : [
                  BoxShadow(
                    color: const Color(0xFF4589FF).withOpacity(0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                    spreadRadius: -2,
                  ),
                ],
        ),
        child: _isLoading
            ? const Padding(
                padding: EdgeInsets.all(13),
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: Color(0xFF4589FF),
                ),
              )
            : const Icon(
                Icons.arrow_upward_rounded,
                color: Colors.white,
                size: 20,
              ),
      ),
    );
  }

  // ─── HANDLE SEND ───────────────────────────────────────────────────────────

  Future<void> _handleSend(String text) async {
    if (_messages.isEmpty) {
      await _saveSession(
          text.length > 25 ? '${text.substring(0, 25)}...' : text);
    }

    final userMsg = ChatMessage(
      user: _currentUser,
      createdAt: DateTime.now(),
      text: text,
    );

    final tempAttachment = _attachment;
    final msgId = userMsg.createdAt.millisecondsSinceEpoch.toString();
    if (tempAttachment != null) _messageAttachments[msgId] = tempAttachment;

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
        attachmentPath: tempAttachment?.path,
      );

      final botMsg = ChatMessage(
        user: _botUser,
        createdAt: DateTime.now(),
        text: "",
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
        onToken: (token) {
          if (mounted) {
            setState(() {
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
          }
        },
      );

      // Ensure the bot message shows the complete final reply
      if (mounted) {
        setState(() {
          final index = _messages.indexWhere((m) =>
              m.user.id == _botUser.id && m.createdAt == botMsg.createdAt);
          if (index != -1) {
            _messages[index] = ChatMessage(
              user: _botUser,
              createdAt: botMsg.createdAt,
              text: reply.trim(),
            );
          }
        });
      }

      await _dbService.saveMessage(
        sessionId: _sessionId,
        content: reply.trim(),
        isBot: true,
        timestamp: botMsg.createdAt,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _messages.insert(
              0,
              ChatMessage(
                user: _botUser,
                createdAt: DateTime.now(),
                text: "Error: $e",
              ),
            ));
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

  // ─── ATTACHMENT ────────────────────────────────────────────────────────────

  Widget _buildAttachmentPreview() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF272727), width: 0.5),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF162840),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.attach_file_rounded,
              color: Color(0xFF4589FF),
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _attachment!.path.split('/').last,
              style: GoogleFonts.dmSans(
                color: const Color(0xFFA0A0A0),
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _attachment = null),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 14,
                color: Color(0xFF666666),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161616),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 3,
                margin: const EdgeInsets.only(top: 8, bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E2E2E),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            _buildAttachmentOption(
              icon: Icons.image_outlined,
              label: 'Galería',
              onTap: () {
                Navigator.pop(ctx);
                _pickImage();
              },
            ),
            _buildAttachmentOption(
              icon: Icons.camera_alt_outlined,
              label: 'Cámara',
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(source: ImageSource.camera);
              },
            ),
            _buildAttachmentOption(
              icon: Icons.insert_drive_file_outlined,
              label: 'Archivo',
              onTap: () {
                Navigator.pop(ctx);
                _pickFile();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: const Color(0xFF777777), size: 18),
      ),
      title: Text(
        label,
        style: GoogleFonts.dmSans(
          color: const Color(0xFFCCCCCC),
          fontSize: 15,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    );
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    final res = await ImagePicker().pickImage(source: source);
    if (res != null) setState(() => _attachment = File(res.path));
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles();
    if (res != null && res.files.single.path != null) {
      setState(() => _attachment = File(res.files.single.path!));
    }
  }

  // ─── OPTIONS ───────────────────────────────────────────────────────────────

  void _showOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161616),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 3,
                margin: const EdgeInsets.only(top: 8, bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E2E2E),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ListTile(
              onTap: () async {
                Navigator.pop(context);
                setState(() => _messages.clear());
                await _dbService.deleteMessages(_sessionId);
              },
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF2D1515),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: Color(0xFFFF5252),
                  size: 18,
                ),
              ),
              title: Text(
                "Limpiar chat",
                style: GoogleFonts.dmSans(color: const Color(0xFFCCCCCC)),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ─── MODEL HELPERS ─────────────────────────────────────────────────────────

  IconData _getModelIcon(AIModel model) {
    if (model.apiValue.contains('qwen')) return Icons.memory_rounded;
    if (model.apiValue.contains('gpt')) return Icons.bolt_rounded;
    if (model.apiValue.contains('claude')) return Icons.psychology_rounded;
    if (model.apiValue.contains('flash') && model.apiValue.contains('lite'))
      return Icons.speed_rounded;
    if (model.apiValue.contains('flash')) return Icons.flash_on_rounded;
    return Icons.auto_awesome_rounded;
  }

  Color _getModelColor(AIModel model) {
    if (model.apiValue.contains('qwen')) return const Color(0xFFA56EFF);
    if (model.apiValue.contains('gpt')) return const Color(0xFF42BE65);
    if (model.apiValue.contains('claude')) return const Color(0xFFFF9A3C);
    return const Color(0xFF4589FF);
  }
}

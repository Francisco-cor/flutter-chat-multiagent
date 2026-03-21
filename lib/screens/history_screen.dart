import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../services/database_service.dart';
import '../models/chat_session.dart';
import '../models/project.dart';
import 'chat_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final DatabaseService _dbService = DatabaseService();

  List<ChatSession> _sessions = [];
  List<Project> _projects = [];
  Project? _selectedProject;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final projects = await _dbService.getProjects();

    if (_selectedProject != null && !projects.contains(_selectedProject)) {
      _selectedProject = null;
    }

    final sessions = await _dbService.getSessionsByProject(_selectedProject?.id);

    setState(() {
      _projects = projects;
      _sessions = sessions;
      _isLoading = false;
    });
  }

  void _onProjectChanged(Project? project) {
    setState(() => _selectedProject = project);
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            _buildProjectChips(),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF4589FF),
                        strokeWidth: 1.5,
                      ),
                    )
                  : _sessions.isEmpty
                      ? _buildEmptyState()
                      : _buildSessionsList(),
            ),
          ],
        ),
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  // ─── HEADER ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sphxric',
                style: GoogleFonts.sora(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFEFEFEF),
                  letterSpacing: -0.8,
                  height: 1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Conversaciones',
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  color: const Color(0xFF484848),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
          _selectedProject != null
              ? _buildCircularHeaderButton(
                  icon: Icons.delete_outline_rounded,
                  onTap: () => _confirmDeleteProject(_selectedProject!),
                  color: const Color(0xFF666666),
                )
              : _buildCircularHeaderButton(
                  icon: Icons.create_new_folder_outlined,
                  onTap: _showCreateProjectDialog,
                  color: const Color(0xFF666666),
                ),
        ],
      ),
    );
  }

  Widget _buildCircularHeaderButton({
    required IconData icon,
    required VoidCallback onTap,
    required Color color,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF282828), width: 0.5),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }

  // ─── PROJECT CHIPS ─────────────────────────────────────────────────────────

  Widget _buildProjectChips() {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _buildProjectChip(null),
          ..._projects.map((p) => _buildProjectChip(p)),
        ],
      ),
    );
  }

  Widget _buildProjectChip(Project? project) {
    final isSelected = _selectedProject == project;
    final color = project != null
        ? Color(project.colorValue)
        : const Color(0xFF4589FF);
    final icon = project != null
        ? IconData(project.iconCodePoint, fontFamily: 'MaterialIcons')
        : Icons.all_inbox_rounded;
    final name = project?.name ?? 'General';

    return GestureDetector(
      onTap: () => _onProjectChanged(project),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : const Color(0xFF181818),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color.withOpacity(0.35) : const Color(0xFF252525),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSelected ? color : const Color(0xFF555555)),
            const SizedBox(width: 6),
            Text(
              name,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                color: isSelected ? color : const Color(0xFF777777),
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── SESSIONS LIST ─────────────────────────────────────────────────────────

  Widget _buildSessionsList() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: const Color(0xFF4589FF),
      backgroundColor: const Color(0xFF1A1A1A),
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 12, bottom: 100),
        itemCount: _sessions.length,
        itemBuilder: (context, index) => _buildSessionCard(_sessions[index], index),
      ),
    );
  }

  Widget _buildSessionCard(ChatSession session, int index) {
    final modelColor = session.initialModel != null
        ? _getModelColor(session.initialModel!)
        : const Color(0xFF333333);

    return Dismissible(
      key: Key(session.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF2D1515),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF6F6F), size: 20),
      ),
      onDismissed: (_) async {
        await _dbService.deleteSession(session.id);
        _loadData();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF181818),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF222222), width: 0.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              splashColor: const Color(0xFF4589FF).withOpacity(0.04),
              highlightColor: Colors.white.withOpacity(0.015),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(existingSession: session),
                  ),
                ).then((_) => _loadData());
              },
              child: Row(
                children: [
                  // Left color accent strip
                  Container(
                    width: 3,
                    height: 72,
                    decoration: BoxDecoration(
                      color: modelColor.withOpacity(0.55),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (session.initialModel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: modelColor.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: modelColor.withOpacity(0.22),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _getModelIcon(session.initialModel!),
                                        size: 10,
                                        color: modelColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _getModelShortName(session.initialModel!),
                                        style: GoogleFonts.dmSans(
                                          fontSize: 10,
                                          color: modelColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                const SizedBox(),
                              Text(
                                _formatDate(session.timestamp),
                                style: GoogleFonts.dmSans(
                                  fontSize: 11,
                                  color: const Color(0xFF424242),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            session.title,
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFFDDDDDD),
                              height: 1.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            session.lastMessage.isNotEmpty
                                ? session.lastMessage
                                : "Sin mensajes",
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              color: const Color(0xFF4A4A4A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: const Color(0xFF2E2E2E),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ).animate().fadeIn(delay: Duration(milliseconds: 35 * index)).slideY(begin: 0.04),
    );
  }

  // ─── FAB ───────────────────────────────────────────────────────────────────

  Widget _buildFAB() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4589FF).withOpacity(0.28),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: -4,
          ),
        ],
      ),
      child: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(initialProjectId: _selectedProject?.id),
            ),
          ).then((_) => _loadData());
        },
        backgroundColor: const Color(0xFF4589FF),
        elevation: 0,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 22),
        icon: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
        label: Text(
          "Nuevo Chat",
          style: GoogleFonts.dmSans(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }

  // ─── EMPTY STATE ────────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFF181818),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF252525), width: 0.5),
            ),
            child: const Icon(
              Icons.chat_bubble_outline_rounded,
              size: 26,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _selectedProject == null ? "Sin conversaciones" : "Carpeta vacía",
            style: GoogleFonts.dmSans(
              color: const Color(0xFF444444),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Toca + para comenzar",
            style: GoogleFonts.dmSans(
              color: const Color(0xFF333333),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  // ─── CREATE PROJECT ─────────────────────────────────────────────────────────

  void _showCreateProjectDialog() {
    final TextEditingController nameController = TextEditingController();

    final List<Color> colors = [
      const Color(0xFF8D8D8D),
      const Color(0xFF4589FF),
      const Color(0xFF42BE65),
      const Color(0xFFA56EFF),
      const Color(0xFF3DDBD9),
      const Color(0xFFFF7EB6),
      const Color(0xFFFFB784),
      const Color(0xFFFF6F6F),
    ];

    final List<IconData> icons = [
      Icons.folder_rounded,
      Icons.work_rounded,
      Icons.school_rounded,
      Icons.code_rounded,
      Icons.book_rounded,
      Icons.design_services_rounded,
      Icons.flight_rounded,
      Icons.music_note_rounded,
      Icons.science_rounded,
      Icons.pets_rounded,
      Icons.sports_esports_rounded,
      Icons.shopping_bag_rounded,
      Icons.movie_rounded,
      Icons.auto_awesome_rounded,
    ];

    Color selectedColor = colors[0];
    IconData selectedIcon = icons[0];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF161616),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
                20, 24, 20, MediaQuery.of(context).viewInsets.bottom + 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle
                Center(
                  child: Container(
                    width: 32,
                    height: 3,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF303030),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                Text(
                  "Nueva Carpeta",
                  style: GoogleFonts.sora(
                    color: const Color(0xFFEFEFEF),
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),

                // Preview
                Center(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: selectedColor.withOpacity(0.1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selectedColor.withOpacity(0.3),
                        width: 0.5,
                      ),
                    ),
                    child: Icon(selectedIcon, color: selectedColor, size: 30),
                  ),
                ),
                const SizedBox(height: 20),

                // Name input
                TextField(
                  controller: nameController,
                  style: GoogleFonts.dmSans(color: const Color(0xFFEFEFEF)),
                  decoration: InputDecoration(
                    hintText: "Nombre de la carpeta",
                    hintStyle: GoogleFonts.dmSans(color: const Color(0xFF444444)),
                    filled: true,
                    fillColor: const Color(0xFF1C1C1C),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF2A2A2A)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF2A2A2A)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF4589FF)),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                  ),
                ),
                const SizedBox(height: 20),

                // Color selector
                Text(
                  "Color",
                  style: GoogleFonts.dmSans(
                    color: const Color(0xFF666666),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: colors.map((color) {
                      final isSelected = color == selectedColor;
                      return GestureDetector(
                        onTap: () =>
                            setModalState(() => selectedColor = color),
                        child: Container(
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(
                                    color: const Color(0xFFEFEFEF),
                                    width: 1.5)
                                : null,
                          ),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // Icon selector
                Text(
                  "Icono",
                  style: GoogleFonts.dmSans(
                    color: const Color(0xFF666666),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: icons.map((icon) {
                    final isSelected = icon == selectedIcon;
                    return GestureDetector(
                      onTap: () =>
                          setModalState(() => selectedIcon = icon),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? selectedColor.withOpacity(0.12)
                              : const Color(0xFF1C1C1C),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? selectedColor.withOpacity(0.4)
                                : const Color(0xFF2A2A2A),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          icon,
                          color: isSelected
                              ? selectedColor
                              : const Color(0xFF555555),
                          size: 20,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                // Create button
                SizedBox(
                  width: double.infinity,
                  child: GestureDetector(
                    onTap: () async {
                      if (nameController.text.trim().isNotEmpty) {
                        await _dbService.createProject(Project(
                          id: const Uuid().v4(),
                          name: nameController.text.trim(),
                          colorValue: selectedColor.value,
                          iconCodePoint: selectedIcon.codePoint,
                        ));
                        Navigator.pop(context);
                        _loadData();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4589FF),
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF4589FF).withOpacity(0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          "Crear carpeta",
                          style: GoogleFonts.dmSans(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      ),
    );
  }

  void _confirmDeleteProject(Project project) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "¿Eliminar carpeta?",
          style: GoogleFonts.sora(
            color: const Color(0xFFEFEFEF),
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        content: Text(
          "Los chats pasarán a 'General'.",
          style: GoogleFonts.dmSans(color: const Color(0xFF777777)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancelar",
              style: GoogleFonts.dmSans(color: const Color(0xFF555555)),
            ),
          ),
          TextButton(
            onPressed: () async {
              await _dbService.deleteProject(project.id);
              Navigator.pop(ctx);
              setState(() => _selectedProject = null);
              _loadData();
            },
            child: Text(
              "Eliminar",
              style: GoogleFonts.dmSans(color: const Color(0xFFFF5252)),
            ),
          ),
        ],
      ),
    );
  }

  // ─── HELPERS ───────────────────────────────────────────────────────────────

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inDays == 0) return DateFormat('HH:mm').format(date);
    if (diff.inDays < 7) return DateFormat('EEEE').format(date);
    return DateFormat('dd/MM').format(date);
  }

  Color _getModelColor(String modelApiValue) {
    if (modelApiValue.contains('qwen')) return const Color(0xFFA56EFF);
    if (modelApiValue.contains('gpt')) return const Color(0xFF42BE65);
    return const Color(0xFF4589FF);
  }

  IconData _getModelIcon(String modelApiValue) {
    if (modelApiValue.contains('qwen')) return Icons.memory_rounded;
    if (modelApiValue.contains('gpt')) return Icons.bolt_rounded;
    return Icons.auto_awesome_rounded;
  }

  String _getModelShortName(String modelApiValue) {
    if (modelApiValue.contains('qwen3:2b')) return 'Qwen3 2B';
    if (modelApiValue.contains('qwen3:4b')) return 'Qwen3 4B';
    if (modelApiValue.contains('gpt-5')) return 'GPT-5';
    if (modelApiValue.contains('flash')) return 'Flash';
    if (modelApiValue.contains('lite')) return 'Lite';
    if (modelApiValue.contains('preview')) return '3.0 Preview';
    return 'Gemini Pro';
  }
}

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

    // Validación: Si el proyecto seleccionado ya no existe (fue borrado), volver a null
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
    setState(() {
      _selectedProject = project;
    });
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF161616),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            _buildProjectSelector(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF4589FF), strokeWidth: 2))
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

  // --- HEADER ---
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Conversaciones',
            style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w600, color: const Color(0xFFF4F4F4)),
          ),
          if (_selectedProject != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFF6F6F6F), size: 20),
              onPressed: () => _confirmDeleteProject(_selectedProject!),
              tooltip: "Eliminar carpeta",
            )
          else
            IconButton(
              icon: const Icon(Icons.create_new_folder_outlined, color: Color(0xFF6F6F6F), size: 20),
              onPressed: _showCreateProjectDialog,
              tooltip: "Crear Proyecto",
            ),
        ],
      ),
    );
  }

  // --- SELECTOR DE PROYECTOS ---
  Widget _buildProjectSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF262626),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF393939)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Project?>(
          value: _selectedProject,
          dropdownColor: const Color(0xFF262626),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF525252), size: 18),
          isExpanded: true,
          hint: Row(
            children: [
              const Icon(Icons.folder_open_rounded, color: Color(0xFF4589FF), size: 17),
              const SizedBox(width: 10),
              Text("General", style: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 14)),
            ],
          ),
          items: [
            DropdownMenuItem<Project?>(
              value: null,
              child: Row(
                children: [
                  const Icon(Icons.folder_open_rounded, color: Color(0xFF4589FF), size: 17),
                  const SizedBox(width: 10),
                  Text("General", style: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 14)),
                ],
              ),
            ),
            ..._projects.map((project) {
              return DropdownMenuItem<Project?>(
                value: project,
                child: Row(
                  children: [
                    Icon(
                      IconData(project.iconCodePoint, fontFamily: 'MaterialIcons'),
                      color: Color(project.colorValue),
                      size: 17,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(project.name, style: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 14), overflow: TextOverflow.ellipsis)),
                  ],
                ),
              );
            }).toList(),
          ],
          onChanged: _onProjectChanged,
        ),
      ),
    );
  }

  // --- DIÁLOGO DE CREACIÓN AVANZADO (ICONOS Y COLORES) ---
  void _showCreateProjectDialog() {
    final TextEditingController nameController = TextEditingController();

    // Paleta sobria Carbon-inspired
    final List<Color> colors = [
      const Color(0xFF8D8D8D), // Gris neutro
      const Color(0xFF4589FF), // Azul Carbon
      const Color(0xFF42BE65), // Verde muted
      const Color(0xFFA56EFF), // Lavender muted
      const Color(0xFF3DDBD9), // Teal muted
      const Color(0xFFFF7EB6), // Rosa muted
      const Color(0xFFFFB784), // Naranja muted
      const Color(0xFFFF6F6F), // Rojo muted
    ];

    // Iconos disponibles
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
    ];

    Color selectedColor = colors[0];
    IconData selectedIcon = icons[0];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Nueva Carpeta", style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 20),

                // Previsualización
                Center(
                  child: Container(
                    width: 64, height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFF262626),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF393939)),
                    ),
                    child: Icon(selectedIcon, color: selectedColor, size: 30),
                  ),
                ),
                const SizedBox(height: 20),

                // Input Nombre
                TextField(
                  controller: nameController,
                  style: GoogleFonts.inter(color: const Color(0xFFF4F4F4)),
                  decoration: InputDecoration(
                    hintText: "Nombre",
                    hintStyle: GoogleFonts.inter(color: const Color(0xFF525252)),
                    filled: true,
                    fillColor: const Color(0xFF262626),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: Color(0xFF393939)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: Color(0xFF393939)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: Color(0xFF4589FF)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Selector de Color
                Text("Color", style: GoogleFonts.inter(color: const Color(0xFF8D8D8D), fontSize: 13, fontWeight: FontWeight.w500)),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: colors.map((color) {
                      final isSelected = color == selectedColor;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedColor = color),
                        child: Container(
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: isSelected ? Border.all(color: const Color(0xFFF4F4F4), width: 1.5) : null,
                          ),
                          child: Container(
                            width: 28, height: 28,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // Selector de Icono
                Text("Icono", style: GoogleFonts.inter(color: const Color(0xFF8D8D8D), fontSize: 13, fontWeight: FontWeight.w500)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: icons.map((icon) {
                    final isSelected = icon == selectedIcon;
                    return GestureDetector(
                      onTap: () => setModalState(() => selectedIcon = icon),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF4589FF).withOpacity(0.15) : const Color(0xFF262626),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF4589FF) : const Color(0xFF393939),
                          ),
                        ),
                        child: Icon(icon, color: isSelected ? const Color(0xFF4589FF) : const Color(0xFF6F6F6F), size: 20),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),

                // Botón Crear
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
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
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4589FF),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0,
                    ),
                    child: Text("Crear", style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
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
        backgroundColor: const Color(0xFF262626),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text("¿Eliminar carpeta?", style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontWeight: FontWeight.w600)),
        content: Text(
          "Los chats pasarán a 'General'.",
          style: GoogleFonts.inter(color: const Color(0xFF8D8D8D)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancelar", style: GoogleFonts.inter(color: const Color(0xFF6F6F6F))),
          ),
          TextButton(
            onPressed: () async {
              await _dbService.deleteProject(project.id);
              Navigator.pop(ctx);
              setState(() => _selectedProject = null);
              _loadData();
            },
            child: Text("Eliminar", style: GoogleFonts.inter(color: const Color(0xFFFF5252))),
          ),
        ],
      ),
    );
  }

  // --- LISTA DE CHATS ---
  Widget _buildSessionsList() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: const Color(0xFF4589FF),
      backgroundColor: const Color(0xFF262626),
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 90),
        itemCount: _sessions.length,
        itemBuilder: (context, index) {
          final session = _sessions[index];
          return _buildSessionCard(session, index);
        },
      ),
    );
  }

  Widget _buildSessionCard(ChatSession session, int index) {
    return Dismissible(
      key: Key(session.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF3D1F1F),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF6F6F), size: 20),
      ),
      onDismissed: (_) async {
        await _dbService.deleteSession(session.id);
        _loadData();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1C),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF393939), width: 0.5),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ChatScreen(existingSession: session),
                ),
              ).then((_) => _loadData());
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (session.initialModel != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF262626),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF393939), width: 0.5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_getModelIcon(session.initialModel!), size: 10, color: _getModelColor(session.initialModel!)),
                              const SizedBox(width: 4),
                              Text(
                                _getModelShortName(session.initialModel!),
                                style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF8D8D8D), fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        _formatDate(session.timestamp),
                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF525252)),
                      ),
                    ],
                  ),
                  Text(
                    session.title,
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: const Color(0xFFF4F4F4)),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    session.lastMessage.isNotEmpty ? session.lastMessage : "Sin mensajes",
                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF6F6F6F)),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ).animate().fadeIn(delay: Duration(milliseconds: 40 * index)).slideY(begin: 0.05),
    );
  }

  Widget _buildFAB() {
    return FloatingActionButton.extended(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(initialProjectId: _selectedProject?.id),
          ),
        ).then((_) => _loadData());
      },
      backgroundColor: const Color(0xFF4589FF),
      elevation: 0,
      icon: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
      label: Text("Nuevo Chat", style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.chat_bubble_outline_rounded, size: 40, color: Color(0xFF393939)),
          const SizedBox(height: 12),
          Text(
            _selectedProject == null ? "Sin conversaciones" : "Carpeta vacía",
            style: GoogleFonts.inter(color: const Color(0xFF525252), fontSize: 14),
          ),
        ],
      ),
    );
  }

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
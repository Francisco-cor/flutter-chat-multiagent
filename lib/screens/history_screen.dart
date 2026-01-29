import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'dart:math';

import '../services/database_service.dart';
import '../services/chat_api_service.dart';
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
      backgroundColor: Colors.black,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF000000), Color(0xFF0A0A0A), Color(0xFF000000)],
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              _buildProjectSelector(),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF3B82F6)))
                    : _sessions.isEmpty
                    ? _buildEmptyState()
                    : _buildSessionsList(),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  // --- HEADER ---
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Mis Conversaciones',
            style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          // Botón para borrar proyecto actual (si no es el default)
          if (_selectedProject != null)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => _confirmDeleteProject(_selectedProject!),
              tooltip: "Eliminar carpeta",
            )
          else
            IconButton(
              icon: const Icon(Icons.create_new_folder_outlined, color: Colors.white54),
              onPressed: _showCreateProjectDialog,
              tooltip: "Crear Proyecto",
            ),
        ],
      ),
    );
  }

  // --- SELECTOR DE PROYECTOS (CORREGIDO) ---
  Widget _buildProjectSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Project?>(
          value: _selectedProject,
          dropdownColor: const Color(0xFF1A1A1A),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white54),
          isExpanded: true,
          hint: Row(
            children: [
              const Icon(Icons.folder_open_rounded, color: Color(0xFF3B82F6), size: 20),
              const SizedBox(width: 12),
              Text("Chats Generales (Sueltos)", style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w500)),
            ],
          ),
          items: [
            DropdownMenuItem<Project?>(
              value: null,
              child: Row(
                children: [
                  const Icon(Icons.folder_open_rounded, color: Color(0xFF3B82F6), size: 20),
                  const SizedBox(width: 12),
                  Text("Chats Generales", style: GoogleFonts.inter(color: Colors.white)),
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
                        size: 20
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(project.name, style: GoogleFonts.inter(color: Colors.white), overflow: TextOverflow.ellipsis)),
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

    // Colores disponibles (Estilo Apple/Notion)
    final List<Color> colors = [
      const Color(0xFFFFFFFF), // Blanco (Default)
      const Color(0xFFFF453A), // Rojo
      const Color(0xFFFF9F0A), // Naranja
      const Color(0xFFFFD60A), // Amarillo
      const Color(0xFF30D158), // Verde
      const Color(0xFF0A84FF), // Azul
      const Color(0xFFBF5AF2), // Violeta
      const Color(0xFFFF375F), // Rosa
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
      backgroundColor: const Color(0xFF151515),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Nueva Carpeta", style: GoogleFonts.inter(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),

                  // Previsualización
                  Center(
                    child: Container(
                      width: 80, height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2A2A2A),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Icon(selectedIcon, color: selectedColor, size: 40),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Input Nombre
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: "Nombre (Ej: Trabajo)",
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF2A2A2A),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Selector de Color
                  Text("Color", style: GoogleFonts.inter(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: colors.map((color) {
                        final isSelected = color == selectedColor;
                        return GestureDetector(
                          onTap: () => setModalState(() => selectedColor = color),
                          child: Container(
                            margin: const EdgeInsets.only(right: 12),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: isSelected ? Border.all(color: Colors.white, width: 2) : null,
                            ),
                            child: Container(
                              width: 32, height: 32,
                              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Selector de Icono
                  Text("Icono", style: GoogleFonts.inter(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: icons.map((icon) {
                      final isSelected = icon == selectedIcon;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedIcon = icon),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFF3B82F6).withOpacity(0.2) : const Color(0xFF2A2A2A),
                            borderRadius: BorderRadius.circular(12),
                            border: isSelected ? Border.all(color: const Color(0xFF3B82F6)) : null,
                          ),
                          child: Icon(icon, color: isSelected ? const Color(0xFF3B82F6) : Colors.white54, size: 24),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 32),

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
                        backgroundColor: const Color(0xFF3B82F6),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text("Crear Carpeta", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            );
          }
      ),
    );
  }

  void _confirmDeleteProject(Project project) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text("¿Eliminar carpeta?", style: TextStyle(color: Colors.white)),
        content: const Text(
          "Los chats dentro de esta carpeta NO se borrarán, pasarán a 'Chats Generales'.",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancelar", style: TextStyle(color: Colors.white54))),
          TextButton(
            onPressed: () async {
              await _dbService.deleteProject(project.id);
              Navigator.pop(ctx);
              setState(() => _selectedProject = null); // Volver a general
              _loadData();
            },
            child: const Text("Eliminar", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  // --- LISTA DE CHATS (IGUAL QUE ANTES) ---
  Widget _buildSessionsList() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: const Color(0xFF3B82F6),
      backgroundColor: const Color(0xFF1A1A1A),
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
        color: Colors.red.withOpacity(0.8),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) async {
        await _dbService.deleteSession(session.id);
        _loadData();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF151515),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ChatScreen(existingSession: session),
                ),
              ).then((_) => _loadData());
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (session.initialModel != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: _getModelColor(session.initialModel!).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: _getModelColor(session.initialModel!).withOpacity(0.3), width: 0.5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_getModelIcon(session.initialModel!), size: 10, color: _getModelColor(session.initialModel!)),
                              const SizedBox(width: 4),
                              Text(
                                _getModelShortName(session.initialModel!),
                                style: GoogleFonts.inter(fontSize: 10, color: _getModelColor(session.initialModel!), fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        _formatDate(session.timestamp),
                        style: GoogleFonts.inter(fontSize: 11, color: Colors.white38),
                      ),
                    ],
                  ),
                  Text(
                    session.title,
                    style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    session.lastMessage.isNotEmpty ? session.lastMessage : "Nueva conversación",
                    style: GoogleFonts.inter(fontSize: 13, color: Colors.white54),
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ).animate().fadeIn(delay: Duration(milliseconds: 50 * index)).slideY(begin: 0.1),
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
      backgroundColor: const Color(0xFF3B82F6),
      icon: const Icon(Icons.add, color: Colors.white),
      label: const Text("Nuevo Chat", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat_bubble_outline, size: 60, color: Colors.white.withOpacity(0.1)),
          const SizedBox(height: 16),
          Text(
            _selectedProject == null ? "No hay chats sueltos" : "Carpeta vacía",
            style: GoogleFonts.inter(color: Colors.white38, fontSize: 16),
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
    if (modelApiValue.contains('gpt')) return const Color(0xFF10B981);
    if (modelApiValue.contains('flash')) return const Color(0xFFF59E0B);
    if (modelApiValue.contains('preview')) return const Color(0xFFD946EF);
    return const Color(0xFF3B82F6);
  }

  IconData _getModelIcon(String modelApiValue) {
    if (modelApiValue.contains('gpt')) return Icons.bolt;
    return Icons.auto_awesome;
  }

  String _getModelShortName(String modelApiValue) {
    if (modelApiValue.contains('gpt-5')) return 'GPT-5';
    if (modelApiValue.contains('flash')) return 'Gemini Flash';
    if (modelApiValue.contains('lite')) return 'Gemini Lite';
    if (modelApiValue.contains('preview')) return 'Gemini 3.0';
    return 'Gemini Pro';
  }
}
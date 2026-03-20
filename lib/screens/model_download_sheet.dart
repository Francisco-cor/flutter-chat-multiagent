import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/local_inference_service.dart';

/// Sheet que aparece cuando el modelo local no se encuentra en el dispositivo.
/// Guía al usuario para que copie el archivo via USB.
class ModelNotFoundSheet extends StatefulWidget {
  final String modelApiValue;
  final String modelDisplayName;
  final VoidCallback onModelFound; // llamado al refrescar y encontrar el modelo

  const ModelNotFoundSheet({
    super.key,
    required this.modelApiValue,
    required this.modelDisplayName,
    required this.onModelFound,
  });

  @override
  State<ModelNotFoundSheet> createState() => _ModelNotFoundSheetState();
}

class _ModelNotFoundSheetState extends State<ModelNotFoundSheet> {
  final _service = LocalInferenceService.instance;
  String? _copyPath;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadPath();
  }

  Future<void> _loadPath() async {
    final path = await _service.expectedCopyPath(widget.modelApiValue);
    if (mounted) setState(() => _copyPath = path);
  }

  Future<void> _checkAgain() async {
    setState(() => _checking = true);
    final found = await _service.isAvailable(widget.modelApiValue);
    setState(() => _checking = false);
    if (found && mounted) {
      Navigator.pop(context);
      widget.onModelFound();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Archivo no encontrado en $_copyPath',
              style: GoogleFonts.inter(fontSize: 13)),
          backgroundColor: const Color(0xFF262626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = kLocalModels[widget.modelApiValue]!;
    final fileSizeGb = (info.sizeBytes / 1e9).toStringAsFixed(1);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1C),
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 36, height: 3,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                  color: const Color(0xFF525252),
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: const Color(0xFF262626),
                    borderRadius: BorderRadius.circular(6)),
                child: const Icon(Icons.memory_rounded,
                    color: Color(0xFFA56EFF), size: 18),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.modelDisplayName,
                      style: GoogleFonts.inter(
                          color: const Color(0xFFF4F4F4),
                          fontWeight: FontWeight.w600,
                          fontSize: 15)),
                  Text('$fileSizeGb GB · ${info.fileName}',
                      style: GoogleFonts.inter(
                          color: const Color(0xFF6F6F6F), fontSize: 12)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 20),
          Divider(color: const Color(0xFF393939), height: 1),
          const SizedBox(height: 20),

          Text('Archivo no encontrado',
              style: GoogleFonts.inter(
                  color: const Color(0xFFF4F4F4),
                  fontWeight: FontWeight.w600,
                  fontSize: 14)),
          const SizedBox(height: 6),
          Text(
            'Conecta el dispositivo por USB y copia el archivo .gguf a esta ruta:',
            style: GoogleFonts.inter(
                color: const Color(0xFF8D8D8D), fontSize: 13, height: 1.5),
          ),

          const SizedBox(height: 14),

          // Ruta copiable
          if (_copyPath != null)
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: _copyPath!));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Ruta copiada',
                        style: GoogleFonts.inter(fontSize: 13)),
                    backgroundColor: const Color(0xFF262626),
                    duration: const Duration(milliseconds: 1200),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF262626),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF393939)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _copyPath!,
                        style: GoogleFonts.jetBrainsMono(
                          color: const Color(0xFF78A9FF),
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.copy_rounded,
                        color: Color(0xFF525252), size: 16),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Pasos
          _step('1', 'PC → Android Studio Device Explorer, o cualquier\ngestor de archivos con modo MTP/PTP'),
          _step('2', 'Navega a la ruta de arriba y copia el .gguf'),
          _step('3', 'Pulsa "Verificar" abajo para que la app lo detecte'),

          const SizedBox(height: 20),

          // Botón verificar
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _checking ? null : _checkAgain,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF393939),
                disabledBackgroundColor: const Color(0xFF2A2A2A),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
              child: _checking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white54))
                  : Text('Verificar',
                      style: GoogleFonts.inter(
                          color: const Color(0xFFC6C6C6),
                          fontWeight: FontWeight.w500)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _step(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.only(top: 1, right: 10),
            decoration: const BoxDecoration(
              color: Color(0xFF393939),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(number,
                  style: GoogleFonts.inter(
                      color: const Color(0xFF8D8D8D),
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
          ),
          Expanded(
            child: Text(text,
                style: GoogleFonts.inter(
                    color: const Color(0xFF8D8D8D),
                    fontSize: 12,
                    height: 1.5)),
          ),
        ],
      ),
    );
  }
}

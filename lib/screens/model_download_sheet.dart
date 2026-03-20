import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/local_inference_service.dart';

/// Bottom sheet que gestiona la descarga de un modelo local.
/// Se muestra automáticamente cuando el usuario selecciona un modelo Qwen
/// que todavía no está descargado.
class ModelDownloadSheet extends StatefulWidget {
  final String modelApiValue;
  final String modelDisplayName;
  final VoidCallback onReady; // llamado cuando el modelo ya está listo para usar

  const ModelDownloadSheet({
    super.key,
    required this.modelApiValue,
    required this.modelDisplayName,
    required this.onReady,
  });

  @override
  State<ModelDownloadSheet> createState() => _ModelDownloadSheetState();
}

class _ModelDownloadSheetState extends State<ModelDownloadSheet> {
  final _service = LocalInferenceService.instance;
  CancelToken? _cancelToken;

  _State _state = _State.idle;
  double _progress = 0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _errorMessage;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  Future<void> _startDownload() async {
    setState(() {
      _state = _State.downloading;
      _progress = 0;
      _errorMessage = null;
    });
    _cancelToken = CancelToken();
    try {
      await _service.download(
        widget.modelApiValue,
        cancelToken: _cancelToken,
        onProgress: (progress, received, total) {
          if (mounted) {
            setState(() {
              _progress = progress;
              _receivedBytes = received;
              _totalBytes = total;
            });
          }
        },
      );
      if (mounted) {
        setState(() => _state = _State.done);
        await Future.delayed(const Duration(milliseconds: 600));
        if (mounted) {
          Navigator.pop(context);
          widget.onReady();
        }
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        if (mounted) setState(() => _state = _State.idle);
      } else {
        if (mounted) setState(() { _state = _State.error; _errorMessage = e.message; });
      }
    } catch (e) {
      if (mounted) setState(() { _state = _State.error; _errorMessage = e.toString(); });
    }
  }

  void _cancel() {
    _cancelToken?.cancel();
    setState(() => _state = _State.idle);
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final info = kLocalModels[widget.modelApiValue]!;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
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
              decoration: BoxDecoration(color: const Color(0xFF525252), borderRadius: BorderRadius.circular(2)),
            ),
          ),

          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFF262626), borderRadius: BorderRadius.circular(6)),
                child: const Icon(Icons.memory_rounded, color: Color(0xFFA56EFF), size: 20),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.modelDisplayName, style: GoogleFonts.inter(color: const Color(0xFFF4F4F4), fontWeight: FontWeight.w600, fontSize: 15)),
                  Text('Modelo local · ${_formatBytes(info.sizeBytes)}', style: GoogleFonts.inter(color: const Color(0xFF6F6F6F), fontSize: 12)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Cuerpo según estado
          if (_state == _State.idle) ...[
            Text(
              'Este modelo corre completamente en tu dispositivo.\nNecesitas descargar el archivo GGUF una sola vez (~${_formatBytes(info.sizeBytes)}).',
              style: GoogleFonts.inter(color: const Color(0xFF8D8D8D), fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _startDownload,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4589FF),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  elevation: 0,
                ),
                child: Text('Descargar modelo', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ),
          ] else if (_state == _State.downloading) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Descargando...', style: GoogleFonts.inter(color: const Color(0xFFC6C6C6), fontSize: 13)),
                Text(
                  '${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}',
                  style: GoogleFonts.inter(color: const Color(0xFF6F6F6F), fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 4,
                backgroundColor: const Color(0xFF262626),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF4589FF)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${(_progress * 100).toStringAsFixed(1)}%',
              style: GoogleFonts.inter(color: const Color(0xFF525252), fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _cancel,
              child: Text('Cancelar', style: GoogleFonts.inter(color: const Color(0xFF6F6F6F))),
            ),
          ] else if (_state == _State.done) ...[
            Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF42BE65), size: 20),
                const SizedBox(width: 8),
                Text('Listo', style: GoogleFonts.inter(color: const Color(0xFF42BE65), fontSize: 14)),
              ],
            ),
          ] else if (_state == _State.error) ...[
            Text('Error: $_errorMessage', style: GoogleFonts.inter(color: const Color(0xFFFF6F6F), fontSize: 13)),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _startDownload,
              child: Text('Reintentar', style: GoogleFonts.inter(color: const Color(0xFF4589FF))),
            ),
          ],
        ],
      ),
    );
  }
}

enum _State { idle, downloading, done, error }

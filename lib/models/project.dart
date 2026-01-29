import 'package:flutter/material.dart';

class Project {
  final String id;
  final String name;
  final int colorValue;
  final int iconCodePoint; // Guardamos el código del icono (ej: Icons.work.codePoint)

  Project({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.iconCodePoint,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'color': colorValue,
      'icon': iconCodePoint,
    };
  }

  factory Project.fromMap(Map<String, dynamic> map) {
    return Project(
      id: map['id'],
      name: map['name'],
      colorValue: map['color'] ?? 0xFF4169E1,
      // Por defecto usamos el icono de carpeta si es nulo (migración)
      iconCodePoint: map['icon'] ?? Icons.folder_open_rounded.codePoint,
    );
  }

  // --- SOLUCIÓN DEL ERROR DEL DROPDOWN ---
  // Esto le dice a Flutter que dos proyectos son iguales si tienen el mismo ID,
  // independientemente de si son instancias diferentes en memoria.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Project && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
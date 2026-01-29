class ChatSession {
  final String id;
  final String title;
  final String lastMessage;
  final DateTime timestamp;
  final bool isPinned;
  final String? projectId;    // Nuevo: ID del proyecto (puede ser null si es suelto)
  final String? initialModel; // Nuevo: Modelo con el que se inició

  ChatSession({
    required this.id,
    required this.title,
    this.lastMessage = '',
    required this.timestamp,
    this.isPinned = false,
    this.projectId,
    this.initialModel,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'lastMessage': lastMessage,
      'timestamp': timestamp.toIso8601String(),
      'isPinned': isPinned ? 1 : 0,
      'projectId': projectId,
      'initialModel': initialModel,
    };
  }

  factory ChatSession.fromMap(Map<String, dynamic> map) {
    return ChatSession(
      id: map['id'],
      title: map['title'],
      lastMessage: map['lastMessage'] ?? '',
      timestamp: DateTime.parse(map['timestamp']),
      isPinned: map['isPinned'] == 1,
      projectId: map['projectId'],
      initialModel: map['initialModel'],
    );
  }
}
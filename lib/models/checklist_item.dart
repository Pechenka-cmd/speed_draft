import 'package:uuid/uuid.dart';

class ChecklistItem {
  String id;
  String text;
  bool isDone;

  ChecklistItem({
    String? id,
    required this.text,
    this.isDone = false,
  }) : id = id ?? const Uuid().v4();

  // Конвертація в Map для JSON
  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'isDone': isDone,
      };

  // Створення об'єкта з Map (JSON)
  factory ChecklistItem.fromJson(Map<String, dynamic> json) => ChecklistItem(
        id: json['id'],
        text: json['text'] ?? '',
        isDone: json['isDone'] ?? false,
      );
}

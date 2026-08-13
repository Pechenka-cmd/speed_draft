import 'package:flutter/material.dart';
import '../models/checklist_item.dart';

class ChecklistEditorWidget extends StatefulWidget {
  final List<ChecklistItem> items;
  final ValueChanged<List<ChecklistItem>> onChanged;

  const ChecklistEditorWidget({
    super.key,
    required this.items,
    required this.onChanged,
  });

  @override
  State<ChecklistEditorWidget> createState() => _ChecklistEditorWidgetState();
}

class _ChecklistEditorWidgetState extends State<ChecklistEditorWidget> {
  final TextEditingController _itemController = TextEditingController();

  void _addItem() {
    final text = _itemController.text.trim();
    if (text.isNotEmpty) {
      final updatedList = List<ChecklistItem>.from(widget.items)
        ..add(ChecklistItem(text: text));
      widget.onChanged(updatedList);
      _itemController.clear();
    }
  }

  void _removeItem(int index) {
    final updatedList = List<ChecklistItem>.from(widget.items)..removeAt(index);
    widget.onChanged(updatedList);
  }

  void _toggleItem(int index, bool? value) {
    final updatedList = List<ChecklistItem>.from(widget.items);
    updatedList[index].isDone = value ?? false;
    widget.onChanged(updatedList);
  }

  void _editItem(int index) {
    final controller =
        TextEditingController(text: widget.items[index].text);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Редагувати пункт'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Зберегти'),
          ),
        ],
      ),
    ).then((confirmed) {
      final newText = controller.text.trim();
      if (confirmed == true && newText.isNotEmpty) {
        final updatedList = List<ChecklistItem>.from(widget.items);
        updatedList[index].text = newText;
        widget.onChanged(updatedList);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Поле додавання нового пункту
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _itemController,
                decoration: const InputDecoration(
                  hintText: 'Додати пункт...',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _addItem(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _addItem,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Список пунктів із можливістю сортирування та видалення
        if (widget.items.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles:
                  false, // <-- ВИМКНЕНО автоматичний drag-handle!
              itemCount: widget.items.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                final updatedList = List<ChecklistItem>.from(widget.items);
                final item = updatedList.removeAt(oldIndex);
                updatedList.insert(newIndex, item);
                widget.onChanged(updatedList);
              },
              itemBuilder: (context, index) {
                final item = widget.items[index];
                return ListTile(
                  key: ValueKey(item.id),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onTap: () => _editItem(index),
                  leading: Checkbox(
                    value: item.isDone,
                    onChanged: (val) => _toggleItem(index, val),
                  ),
                  title: Text(
                    item.text,
                    style: TextStyle(
                      decoration:
                          item.isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Кнопка редагування тексту пункту
                      IconButton(
                        icon: const Icon(Icons.edit,
                            size: 18, color: Colors.grey),
                        onPressed: () => _editItem(index),
                      ),
                      // Явно задана кнопка для перетягування (Drag Handle)
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8.0),
                          child: Icon(Icons.drag_indicator, color: Colors.grey),
                        ),
                      ),
                      // Кнопка видалення (тепер стоїть окремо)
                      IconButton(
                        icon: const Icon(Icons.close,
                            size: 20, color: Colors.red),
                        onPressed: () => _removeItem(index),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

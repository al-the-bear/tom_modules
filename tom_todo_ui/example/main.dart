// tom_todo_ui's checklist over a host's list of todos: every change the user
// makes (insert, retitle, done, reorder, remove, details) arrives as one
// edit, which the host applies to its list and writes under the edit's label.
import 'package:material_ui/material_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

void main() => runApp(const MaterialApp(home: ShoppingList()));

class ShoppingList extends StatefulWidget {
  const ShoppingList({super.key});

  @override
  State<ShoppingList> createState() => _ShoppingListState();
}

class _ShoppingListState extends State<ShoppingList> {
  final _items = [
    TomItem(id: 'milk', headline: 'Milk'),
    TomItem(id: 'bread', headline: 'Bread', status: TomTodoStatus.completed),
  ];

  void _onEdit(TomChecklistEdit edit) {
    // The host's write: here, the list in memory. A real host stores it
    // under edit.label, so its undo history names it.
    setState(() => edit.applyTo(_items));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TomTodoChecklist(items: _items, onEdit: _onEdit, author: 'me'),
  );
}

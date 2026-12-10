import 'package:material_ui/material_ui.dart';

import '../../api.dart';
import '../../widgets.dart';

/// Super admin only: grant or revoke the ADMIN role.
class AdminsPage extends StatefulWidget {
  const AdminsPage({super.key});

  @override
  State<AdminsPage> createState() => _AdminsPageState();
}

class _AdminsPageState extends State<AdminsPage> {
  int _key = 0;

  Future<void> _add() async {
    final employees = ((await guard(context, () => Api.get('/api/employees'))) as List?)
        ?.map((e) => Json.from(e))
        .where((e) => e['isActive'] == true && (e['roles'] as List).isEmpty)
        .toList();
    if (employees == null || !mounted) return;
    int? selected;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Jadikan admin'),
          content: SizedBox(
            width: 420,
            child: DropdownButtonFormField<int>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Pilih employee'),
              items: [for (final e in employees) DropdownMenuItem(value: e['id'] as int, child: Text('${e['name']} (${e['employeeNo']})'))],
              onChanged: (v) => setSt(() => selected = v),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: selected == null ? null : () => Navigator.pop(c, true), child: const Text('Jadikan admin')),
          ],
        ),
      ),
    );
    if (ok != true || selected == null || !mounted) return;
    final res = await guard(context, () => Api.post('/api/admins/$selected'));
    if (res != null && mounted) setState(() => _key++);
  }

  Future<void> _remove(Json e) async {
    if (!await confirmDialog(context, 'Buang role admin daripada ${e['name']}?', okLabel: 'Buang', danger: true)) return;
    if (!mounted) return;
    final res = await guard(context, () => Api.delete('/api/admins/${e['id']}'));
    if (res != null && mounted) setState(() => _key++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.person_add), label: const Text('Tambah admin')),
      body: LoadBox<List<dynamic>>(
        key: ValueKey(_key),
        load: () async => (await Api.get('/api/admins')) as List<dynamic>,
        builder: (context, list, reload) => Constrained(
          maxWidth: 700,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: list.length,
            itemBuilder: (c, i) {
              final e = Json.from(list[i]);
              final roles = List<String>.from(e['roles']);
              final isSuper = roles.contains('SUPER_ADMIN');
              return Card(
                child: ListTile(
                  title: Text('${e['name']} (${e['employeeNo']})'),
                  subtitle: Text('${e['email']}  •  ${roles.join(', ')}'),
                  trailing: isSuper ? null : IconButton(tooltip: 'Buang admin', icon: const Icon(Icons.person_remove), onPressed: () => _remove(e)),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

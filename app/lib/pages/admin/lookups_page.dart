import 'package:material_ui/material_ui.dart';

import '../../api.dart';
import '../../widgets.dart';

class LookupsPage extends StatelessWidget {
  const LookupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: const [
        TabBar(tabs: [Tab(text: 'Department'), Tab(text: 'Position')]),
        Expanded(
          child: TabBarView(children: [
            _LookupList(path: '/api/departments', noun: 'department'),
            _LookupList(path: '/api/positions', noun: 'position'),
          ]),
        ),
      ]),
    );
  }
}

class _LookupList extends StatefulWidget {
  final String path;
  final String noun;
  const _LookupList({required this.path, required this.noun});

  @override
  State<_LookupList> createState() => _LookupListState();
}

class _LookupListState extends State<_LookupList> {
  int _key = 0;

  Future<void> _edit([Json? item]) async {
    final name = TextEditingController(text: item?['name'] ?? '');
    bool active = item?['isActive'] ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text(item == null ? '${widget.noun} baru' : 'Edit ${widget.noun}'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Nama')),
              if (item != null) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Aktif'), value: active, onChanged: (v) => setSt(() => active = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final body = {'name': name.text.trim(), 'isActive': active};
    final res = await guard(context, () => item == null ? Api.post(widget.path, body) : Api.put('${widget.path}/${item['id']}', body));
    if (res != null && mounted) setState(() => _key++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text('Tambah ${widget.noun}')),
      body: LoadBox<List<dynamic>>(
        key: ValueKey(_key),
        load: () async => (await Api.get(widget.path)) as List<dynamic>,
        builder: (context, list, reload) {
          if (list.isEmpty) return Center(child: Text('Belum ada ${widget.noun}.'));
          return Constrained(
            maxWidth: 600,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: list.length,
              itemBuilder: (c, i) {
                final item = Json.from(list[i]);
                return Card(
                  child: ListTile(
                    title: Text(item['name']),
                    subtitle: item['isActive'] == true ? null : const Text('Tidak aktif'),
                    trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _edit(item)),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

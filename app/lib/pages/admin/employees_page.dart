import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../widgets.dart';

Future<Json> _loadLookups() async {
  final d = await Api.get('/api/departments') as List;
  final p = await Api.get('/api/positions') as List;
  return {'departments': d, 'positions': p};
}

class EmployeesPage extends StatelessWidget {
  const EmployeesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LoadBox<Json>(
      load: _loadLookups,
      builder: (context, lookups, _) => _EmployeesView(
        departments: (lookups['departments'] as List).map((e) => Json.from(e)).toList(),
        positions: (lookups['positions'] as List).map((e) => Json.from(e)).toList(),
      ),
    );
  }
}

class _EmployeesView extends StatefulWidget {
  final List<Json> departments;
  final List<Json> positions;
  const _EmployeesView({required this.departments, required this.positions});

  @override
  State<_EmployeesView> createState() => _EmployeesViewState();
}

class _EmployeesViewState extends State<_EmployeesView> {
  final _search = TextEditingController();
  int? _dept;
  int? _pos;
  int _key = 0;

  Future<void> _form([Json? e]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (c) => _EmployeeDialog(employee: e, departments: widget.departments, positions: widget.positions),
    );
    if (done == true && mounted) setState(() => _key++);
  }

  Future<void> _sendSetup(Json e) async {
    final res = await guard(context, () => Api.post('/api/employees/${e['id']}/send-setup-email'));
    if (res != null && mounted) await showSetupResult(context, res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _form(), icon: const Icon(Icons.person_add), label: const Text('Employee baru')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _search,
                onSubmitted: (_) => setState(() => _key++),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari nama / no / email', border: OutlineInputBorder(), isDense: true),
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<int?>(
                initialValue: _dept,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Department', border: OutlineInputBorder(), isDense: true),
                items: [const DropdownMenuItem(value: null, child: Text('Semua')), for (final d in widget.departments) DropdownMenuItem(value: d['id'] as int, child: Text(d['name']))],
                onChanged: (v) => setState(() {
                  _dept = v;
                  _key++;
                }),
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<int?>(
                initialValue: _pos,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Position', border: OutlineInputBorder(), isDense: true),
                items: [const DropdownMenuItem(value: null, child: Text('Semua')), for (final p in widget.positions) DropdownMenuItem(value: p['id'] as int, child: Text(p['name']))],
                onChanged: (v) => setState(() {
                  _pos = v;
                  _key++;
                }),
              ),
            ),
            FilledButton(onPressed: () => setState(() => _key++), child: const Text('Cari')),
          ]),
        ),
        Expanded(
          child: LoadBox<List<dynamic>>(
            key: ValueKey(_key),
            load: () async => (await Api.get('/api/employees', query: {'search': _search.text.trim(), 'departmentId': _dept, 'positionId': _pos})) as List<dynamic>,
            builder: (context, list, reload) {
              if (list.isEmpty) return const Center(child: Text('Tiada employee.'));
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('No')),
                      DataColumn(label: Text('Nama')),
                      DataColumn(label: Text('Email')),
                      DataColumn(label: Text('Department')),
                      DataColumn(label: Text('Position')),
                      DataColumn(label: Text('Role')),
                      DataColumn(label: Text('Akaun')),
                      DataColumn(label: Text('')),
                    ],
                    rows: [
                      for (final raw in list)
                        () {
                          final e = Json.from(raw);
                          final roles = List<String>.from(e['roles']);
                          return DataRow(cells: [
                            DataCell(Text(e['employeeNo'])),
                            DataCell(Text(e['name'])),
                            DataCell(Text(e['email'])),
                            DataCell(Text(e['department'] ?? '-')),
                            DataCell(Text(e['position'] ?? '-')),
                            DataCell(Text(roles.isEmpty ? '-' : roles.join(', '))),
                            DataCell(Text(e['isActive'] != true ? 'Tidak aktif' : e['hasPassword'] == true ? 'Aktif' : 'Belum set kata laluan')),
                            DataCell(Row(children: [
                              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () async {
                                await _form(e);
                              }),
                              if (e['hasPassword'] != true && e['isActive'] == true)
                                IconButton(tooltip: 'Hantar semula email tetapan kata laluan', icon: const Icon(Icons.forward_to_inbox), onPressed: () => _sendSetup(e)),
                            ])),
                          ]);
                        }(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Tells the admin whether the "set password" email went out. In Development the API also returns the link.
Future<void> showSetupResult(BuildContext context, dynamic res) async {
  final sent = res['emailSent'] == true;
  final link = res['setPasswordLink'] as String?;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(sent ? 'Email dihantar' : 'Email tidak dihantar'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(sent ? 'Pautan tetapan kata laluan telah dihantar kepada employee.' : 'Sebab: ${res['emailError'] ?? '-'}\nSemak konfigurasi email, kemudian hantar semula.'),
          if (link != null) ...[
            const SizedBox(height: 12),
            const Text('Pautan (mod pembangunan sahaja):'),
            SelectableText(link, style: const TextStyle(fontSize: 12)),
          ],
        ]),
      ),
      actions: [
        if (link != null) TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: link)), child: const Text('Salin pautan')),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
      ],
    ),
  );
}

class _EmployeeDialog extends StatefulWidget {
  final Json? employee;
  final List<Json> departments;
  final List<Json> positions;
  const _EmployeeDialog({required this.employee, required this.departments, required this.positions});

  @override
  State<_EmployeeDialog> createState() => _EmployeeDialogState();
}

class _EmployeeDialogState extends State<_EmployeeDialog> {
  late final _no = TextEditingController(text: widget.employee?['employeeNo'] ?? '');
  late final _name = TextEditingController(text: widget.employee?['name'] ?? '');
  late final _email = TextEditingController(text: widget.employee?['email'] ?? '');
  late int? _dept = widget.employee?['departmentId'];
  late int? _pos = widget.employee?['positionId'];
  late bool _active = widget.employee?['isActive'] ?? true;
  bool _busy = false;

  Future<void> _save() async {
    if (_dept == null || _pos == null) {
      showMsg(context, 'Pilih department dan position.', error: true);
      return;
    }
    final body = {
      'employeeNo': _no.text.trim(),
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'departmentId': _dept,
      'positionId': _pos,
      'isActive': _active,
    };
    setState(() => _busy = true);
    final editing = widget.employee != null;
    final res = await guard(context, () => editing ? Api.put('/api/employees/${widget.employee!['id']}', body) : Api.post('/api/employees', body));
    if (!mounted) return;
    setState(() => _busy = false);
    if (res == null) return;
    Navigator.pop(context, true);
    if (!editing) await showSetupResult(context, res);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.employee != null;
    return AlertDialog(
      title: Text(editing ? 'Edit employee' : 'Employee baru'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _no, decoration: const InputDecoration(labelText: 'No pekerja')),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (digunakan untuk log masuk)')),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _dept,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Department'),
              items: [for (final d in widget.departments.where((d) => d['isActive'] == true || d['id'] == _dept)) DropdownMenuItem(value: d['id'] as int, child: Text(d['name']))],
              onChanged: (v) => setState(() => _dept = v),
            ),
            DropdownButtonFormField<int>(
              initialValue: _pos,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Position'),
              items: [for (final p in widget.positions.where((p) => p['isActive'] == true || p['id'] == _pos)) DropdownMenuItem(value: p['id'] as int, child: Text(p['name']))],
              onChanged: (v) => setState(() => _pos = v),
            ),
            if (editing) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Aktif'), value: _active, onChanged: (v) => setState(() => _active = v)),
            if (!editing) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Email untuk menetapkan kata laluan akan dihantar secara automatik.', style: TextStyle(fontSize: 12))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
      ],
    );
  }
}

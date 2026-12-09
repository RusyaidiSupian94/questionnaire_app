import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../api.dart';
import '../../widgets.dart';
import 'batches_page.dart';

class BatchDetailPage extends StatefulWidget {
  final int batchId;
  const BatchDetailPage({super.key, required this.batchId});

  @override
  State<BatchDetailPage> createState() => _BatchDetailPageState();
}

class _BatchDetailPageState extends State<BatchDetailPage> {
  int _key = 0;

  @override
  Widget build(BuildContext context) {
    return LoadBox<Json>(
      key: ValueKey(_key),
      load: () async => Json.from(await Api.get('/api/batches/${widget.batchId}')),
      builder: (context, batch, reload) {
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(batch['title']),
              actions: [Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: StatusChip(batch['status'])))],
              bottom: const TabBar(tabs: [Tab(text: 'Soalan'), Tab(text: 'Penerima & Email'), Tab(text: 'Tetapan')]),
            ),
            body: TabBarView(children: [
              _QuestionsTab(batch: batch, reload: reload),
              _RecipientsTab(batchId: widget.batchId, status: batch['status']),
              _SettingsTab(batch: batch, onSaved: () => setState(() => _key++)),
            ]),
          ),
        );
      },
    );
  }
}

// ======================================================================= questions
class _QuestionsTab extends StatelessWidget {
  final Json batch;
  final Future<void> Function() reload;
  const _QuestionsTab({required this.batch, required this.reload});

  static const _typeLabels = {'single': 'Pilih satu', 'multiple': 'Pilih banyak', 'text': 'Teks bebas'};

  Future<void> _edit(BuildContext context, [Json? q]) async {
    final data = await showDialog<Json>(
      context: context,
      barrierDismissible: false,
      builder: (c) => _QuestionDialog(scored: batch['isScored'] == true, initial: q, nextOrder: (batch['questions'] as List).length + 1),
    );
    if (data == null || !context.mounted) return;
    final res = await guard(context, () => q == null
        ? Api.post('/api/batches/${batch['id']}/questions', data)
        : Api.put('/api/questions/${q['id']}', data));
    if (res != null) await reload();
  }

  Future<void> _delete(BuildContext context, Json q) async {
    if (!await confirmDialog(context, 'Padam soalan ini?')) return;
    if (!context.mounted) return;
    final res = await guard(context, () => Api.delete('/api/questions/${q['id']}'));
    if (res != null && context.mounted) {
      showMsg(context, '${res['message']}');
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = (batch['questions'] as List).map((e) => Json.from(e)).toList();
    return Constrained(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.add), label: const Text('Tambah soalan')),
          ),
          const SizedBox(height: 12),
          if (questions.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Belum ada soalan.')),
          for (var i = 0; i < questions.length; i++) _card(context, i, questions[i]),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, int i, Json q) {
    final scored = batch['isScored'] == true;
    final options = (q['options'] as List).map((e) => Json.from(e)).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${i + 1}. ${q['text']}', style: Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () => _edit(context, q)),
            IconButton(tooltip: 'Padam', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(context, q)),
          ]),
          Wrap(spacing: 8, children: [
            Chip(label: Text(_typeLabels[q['type']] ?? q['type']), visualDensity: VisualDensity.compact),
            if (q['isRequired'] == true) const Chip(label: Text('Wajib'), visualDensity: VisualDensity.compact),
            if (scored && q['maxScore'] != null) Chip(label: Text('Maks ${q['maxScore']} markah'), visualDensity: VisualDensity.compact),
          ]),
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 4),
              child: Row(children: [
                Icon(o['isCorrect'] == true ? Icons.check_circle : Icons.circle_outlined, size: 16, color: o['isCorrect'] == true ? Colors.green : Colors.grey),
                const SizedBox(width: 8),
                Expanded(child: Text(o['text'])),
                if (scored && o['score'] != null) Text('${o['score']} markah'),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _OptionRow {
  final TextEditingController text;
  final TextEditingController score;
  bool correct;
  _OptionRow({String text = '', String score = '', this.correct = false})
      : text = TextEditingController(text: text),
        score = TextEditingController(text: score);
}

class _QuestionDialog extends StatefulWidget {
  final bool scored;
  final Json? initial;
  final int nextOrder;
  const _QuestionDialog({required this.scored, required this.initial, required this.nextOrder});

  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial?['text'] ?? '');
  late final TextEditingController _order = TextEditingController(text: '${widget.initial?['sortOrder'] ?? widget.nextOrder}');
  late final TextEditingController _max = TextEditingController(text: widget.initial?['maxScore']?.toString() ?? '');
  late String _type = widget.initial?['type'] ?? 'single';
  late bool _required = widget.initial?['isRequired'] ?? true;
  late final List<_OptionRow> _options = [
    for (final o in (widget.initial?['options'] as List? ?? const []))
      _OptionRow(text: o['text'], score: o['score']?.toString() ?? '', correct: o['isCorrect'] == true),
  ];

  void _preset(List<String> items) => setState(() {
        _options
          ..clear()
          ..addAll(items.map((t) => _OptionRow(text: t)));
      });

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) return showMsg(context, 'Teks soalan diperlukan.', error: true);
    final opts = <Json>[];
    if (_type != 'text') {
      for (var i = 0; i < _options.length; i++) {
        final t = _options[i].text.text.trim();
        if (t.isEmpty) continue;
        opts.add({
          'text': t,
          'isCorrect': _options[i].correct,
          'score': widget.scored ? double.tryParse(_options[i].score.text.trim()) : null,
          'sortOrder': i + 1,
        });
      }
      if (opts.length < 2) return showMsg(context, 'Masukkan sekurang-kurangnya 2 pilihan jawapan.', error: true);
      if (opts.map((o) => o['text']).toSet().length != opts.length) return showMsg(context, 'Pilihan jawapan tidak boleh sama.', error: true);
    }
    Navigator.pop(context, {
      'text': text,
      'type': _type,
      'sortOrder': int.tryParse(_order.text.trim()) ?? widget.nextOrder,
      'isRequired': _required,
      'maxScore': widget.scored ? double.tryParse(_max.text.trim()) : null,
      'options': opts,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Soalan baru' : 'Edit soalan'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _text, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Soalan', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Jenis jawapan', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'single', child: Text('Pilih satu')),
                DropdownMenuItem(value: 'multiple', child: Text('Pilih banyak')),
                DropdownMenuItem(value: 'text', child: Text('Teks bebas')),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'single'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: _order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Susunan', border: OutlineInputBorder()))),
              if (widget.scored) ...[
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Markah maksimum', border: OutlineInputBorder()))),
              ],
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Wajib dijawab'), value: _required, onChanged: (v) => setState(() => _required = v)),
            if (_type != 'text') ...[
              const Divider(),
              Row(children: [
                Text('Pilihan jawapan', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                const Text('Templat: '),
                ActionChip(label: const Text('Ya/Tidak'), onPressed: () => _preset(['Ya', 'Tidak'])),
                const SizedBox(width: 4),
                ActionChip(label: const Text('Skala 1-5'), onPressed: () => _preset(['1', '2', '3', '4', '5'])),
                const SizedBox(width: 4),
                ActionChip(
                  label: const Text('Setuju'),
                  onPressed: () => _preset(['Sangat tidak setuju', 'Tidak setuju', 'Neutral', 'Setuju', 'Sangat setuju']),
                ),
              ]),
              const SizedBox(height: 8),
              for (var i = 0; i < _options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(child: TextField(controller: _options[i].text, decoration: InputDecoration(labelText: 'Pilihan ${i + 1}', border: const OutlineInputBorder(), isDense: true))),
                    if (widget.scored) ...[
                      const SizedBox(width: 8),
                      SizedBox(width: 90, child: TextField(controller: _options[i].score, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Markah', border: OutlineInputBorder(), isDense: true))),
                      Tooltip(
                        message: 'Jawapan betul',
                        child: Checkbox(value: _options[i].correct, onChanged: (v) => setState(() => _options[i].correct = v ?? false)),
                      ),
                    ],
                    IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _options.removeAt(i))),
                  ]),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => setState(() => _options.add(_OptionRow())), icon: const Icon(Icons.add), label: const Text('Tambah pilihan')),
              ),
              if (widget.scored) const Text('Jika markah pilihan kosong, pilihan "betul" mendapat markah maksimum soalan (atau 1).', style: TextStyle(fontSize: 12)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}

// ======================================================================= recipients + email
class _RecipientsTab extends StatefulWidget {
  final int batchId;
  final String status;
  const _RecipientsTab({required this.batchId, required this.status});

  @override
  State<_RecipientsTab> createState() => _RecipientsTabState();
}

class _RecipientsTabState extends State<_RecipientsTab> {
  int _key = 0;
  bool _busy = false;

  void _refresh() => setState(() => _key++);

  Future<List<int>?> _pick(String title, String path, String Function(Json) label) async {
    final items = ((await guard(context, () => Api.get(path))) as List?)?.map((e) => Json.from(e)).toList();
    if (items == null || !mounted) return null;
    final selected = <int>{};
    final search = TextEditingController();
    return showDialog<List<int>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) {
          final q = search.text.trim().toLowerCase();
          final visible = items.where((i) => q.isEmpty || label(i).toLowerCase().contains(q)).toList();
          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 460,
              height: 460,
              child: Column(children: [
                TextField(controller: search, onChanged: (_) => setSt(() {}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari', isDense: true)),
                Expanded(
                  child: ListView(children: [
                    for (final i in visible)
                      CheckboxListTile(
                        dense: true,
                        value: selected.contains(i['id']),
                        title: Text(label(i)),
                        onChanged: (v) => setSt(() => v == true ? selected.add(i['id'] as int) : selected.remove(i['id'])),
                      ),
                  ]),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
              FilledButton(onPressed: () => Navigator.pop(c, selected.toList()), child: Text('Tambah (${selected.length})')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _add(Json body) async {
    final res = await guard(context, () => Api.post('/api/batches/${widget.batchId}/invitations', body));
    if (res != null && mounted) {
      showMsg(context, 'Ditambah: ${res['added']}, sudah wujud: ${res['skippedExisting']}');
      _refresh();
    }
  }

  Future<void> _send(String type) async {
    if (widget.status != 'active') {
      showMsg(context, 'Aktifkan batch (tab Tetapan) sebelum menghantar email.', error: true);
      return;
    }
    final label = type == 'invite' ? 'jemputan kepada semua penerima' : 'peringatan kepada yang belum menjawab';
    if (!await confirmDialog(context, 'Hantar $label?')) return;
    setState(() => _busy = true);
    final res = await guard(context, () => Api.post('/api/batches/${widget.batchId}/send', {'type': type}));
    if (!mounted) return;
    setState(() => _busy = false);
    if (res == null) return;
    final errors = List<String>.from(res['errors'] as List);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keputusan penghantaran'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Berjaya: ${res['sent']} / ${res['total']}'),
            if (errors.isNotEmpty) ...[const SizedBox(height: 8), const Text('Gagal:'), for (final e in errors) Text('• $e', style: const TextStyle(fontSize: 12))],
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
      ),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Constrained(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Tambah penerima', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: () => _add({'all': true}), child: const Text('Semua employee')),
            OutlinedButton(
              onPressed: () async {
                final ids = await _pick('Pilih department', '/api/departments', (j) => j['name']);
                if (ids != null && ids.isNotEmpty) _add({'departmentIds': ids});
              },
              child: const Text('Ikut department'),
            ),
            OutlinedButton(
              onPressed: () async {
                final ids = await _pick('Pilih position', '/api/positions', (j) => j['name']);
                if (ids != null && ids.isNotEmpty) _add({'positionIds': ids});
              },
              child: const Text('Ikut position'),
            ),
            OutlinedButton(
              onPressed: () async {
                final ids = await _pick('Pilih employee', '/api/employees', (j) => '${j['name']} (${j['employeeNo']})');
                if (ids != null && ids.isNotEmpty) _add({'employeeIds': ids});
              },
              child: const Text('Pilih employee'),
            ),
          ]),
          const SizedBox(height: 16),
          Text('Hantar email', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _busy ? null : () => _send('invite'), icon: const Icon(Icons.send), label: const Text('Hantar jemputan')),
            FilledButton.tonalIcon(onPressed: _busy ? null : () => _send('reminder'), icon: const Icon(Icons.notifications), label: const Text('Hantar peringatan')),
          ]),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          const Divider(height: 32),
          SizedBox(
            height: 560,
            child: LoadBox<List<dynamic>>(
              key: ValueKey(_key),
              load: () async => (await Api.get('/api/batches/${widget.batchId}/invitations')) as List<dynamic>,
              builder: (context, list, reload) {
                if (list.isEmpty) return const Center(child: Text('Belum ada penerima.'));
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final r = Json.from(list[i]);
                    return ListTile(
                      dense: true,
                      title: Text('${r['name']} (${r['employeeNo']})'),
                      subtitle: Text('${r['department'] ?? '-'} • ${r['position'] ?? '-'} • dijemput: ${fmtDate(r['sentAt'])}'),
                      leading: StatusChip(r['status']),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Salin pautan',
                          icon: const Icon(Icons.link),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: r['link']));
                            if (context.mounted) showMsg(context, 'Pautan disalin.');
                          },
                        ),
                        IconButton(
                          tooltip: 'Buang',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (!await confirmDialog(context, 'Buang ${r['name']} daripada batch ini?')) return;
                            if (!context.mounted) return;
                            final ok = await guard(context, () => Api.delete('/api/batches/${widget.batchId}/invitations/${r['id']}'));
                            if (ok != null) reload();
                          },
                        ),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================================= settings
class _SettingsTab extends StatelessWidget {
  final Json batch;
  final VoidCallback onSaved;
  const _SettingsTab({required this.batch, required this.onSaved});

  @override
  Widget build(BuildContext context) {
    return Constrained(
      maxWidth: 600,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BatchForm(
            initial: batch,
            submitLabel: 'Simpan',
            onSubmit: (data) async {
              final res = await guard(context, () => Api.put('/api/batches/${batch['id']}', data));
              if (res != null && context.mounted) {
                showMsg(context, 'Disimpan.');
                onSaved();
              }
            },
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            icon: const Icon(Icons.delete_forever),
            label: const Text('Padam batch (hanya draf tanpa jemputan)'),
            onPressed: () async {
              if (!await confirmDialog(context, 'Padam batch ini?')) return;
              if (!context.mounted) return;
              final res = await guard(context, () => Api.delete('/api/batches/${batch['id']}'));
              if (res != null && context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

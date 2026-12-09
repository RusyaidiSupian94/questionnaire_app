import 'package:material_ui/material_ui.dart';

import '../../api.dart';
import '../../widgets.dart';
import 'batch_detail_page.dart';

class BatchesPage extends StatefulWidget {
  const BatchesPage({super.key});

  @override
  State<BatchesPage> createState() => _BatchesPageState();
}

class _BatchesPageState extends State<BatchesPage> {
  int _reloadKey = 0;

  Future<void> _create() async {
    final data = await showDialog<Json>(
      context: context,
      builder: (c) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: BatchForm(submitLabel: 'Cipta', onSubmit: (d) => Navigator.pop(c, d)),
            ),
          ),
        ),
      ),
    );
    if (data == null || !mounted) return;
    final res = await guard(context, () => Api.post('/api/batches', data));
    if (res == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BatchDetailPage(batchId: res['id'] as int)));
    if (mounted) setState(() => _reloadKey++);
  }

  /// Copies a batch (questions, options, scores, email templates) into a new draft batch.
  Future<void> _copy(Json b) async {
    final title = TextEditingController(text: '${b['title']} (salinan)');
    String? start;
    String? end;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Salin batch'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Soalan dan pilihan jawapan disalin. Penerima dan jawapan tidak disalin. Batch baharu berstatus draf.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 12),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Tajuk batch baharu', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                DateTimeField(label: 'Tarikh mula (pilihan)', value: start, onChanged: (v) => setSt(() => start = v)),
                const SizedBox(height: 12),
                DateTimeField(label: 'Tarikh tamat (pilihan)', value: end, onChanged: (v) => setSt(() => end = v)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salin')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final res = await guard(context, () => Api.post('/api/batches/${b['id']}/copy', {
          'title': title.text.trim(),
          'startAt': start,
          'endAt': end,
        }));
    if (res == null || !mounted) return;
    showMsg(context, 'Batch disalin (${res['questionCount']} soalan).');
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BatchDetailPage(batchId: res['id'] as int)));
    if (mounted) setState(() => _reloadKey++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Batch baru')),
      body: LoadBox<List<dynamic>>(
        key: ValueKey(_reloadKey),
        load: () async => (await Api.get('/api/batches')) as List<dynamic>,
        builder: (context, list, reload) {
          if (list.isEmpty) return const Center(child: Text('Belum ada batch. Tekan "Batch baru".'));
          return Constrained(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: list.length,
              itemBuilder: (c, i) {
                final b = Json.from(list[i]);
                return Card(
                  child: ListTile(
                    title: Text(b['title']),
                    subtitle: Text('${b['questionCount']} soalan  •  ${b['submittedCount']}/${b['invitedCount']} menjawab  •  tutup ${fmtDate(b['endAt'])}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (b['isScored'] == true) const Padding(padding: EdgeInsets.only(right: 8), child: Chip(label: Text('Markah'), visualDensity: VisualDensity.compact)),
                      StatusChip(b['status']),
                      IconButton(tooltip: 'Salin batch', icon: const Icon(Icons.copy), onPressed: () => _copy(b)),
                      const Icon(Icons.chevron_right),
                    ]),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BatchDetailPage(batchId: b['id'] as int)));
                      reload();
                    },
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

/// Create / edit form for a batch. [initial] is the batch JSON when editing.
class BatchForm extends StatefulWidget {
  final Json? initial;
  final String submitLabel;
  final void Function(Json data) onSubmit;
  const BatchForm({super.key, this.initial, required this.submitLabel, required this.onSubmit});

  @override
  State<BatchForm> createState() => _BatchFormState();
}

class _BatchFormState extends State<BatchForm> {
  late final TextEditingController _title = TextEditingController(text: widget.initial?['title'] ?? '');
  late final TextEditingController _desc = TextEditingController(text: widget.initial?['description'] ?? '');
  late String? _start = widget.initial?['startAt'];
  late String? _end = widget.initial?['endAt'];
  late bool _scored = widget.initial?['isScored'] == true;
  late String _status = widget.initial?['status'] ?? 'draft';

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _title, decoration: const InputDecoration(labelText: 'Tajuk', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: _desc, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Penerangan', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      DateTimeField(label: 'Tarikh mula', value: _start, onChanged: (v) => setState(() => _start = v)),
      const SizedBox(height: 12),
      DateTimeField(label: 'Tarikh tamat', value: _end, onChanged: (v) => setState(() => _end = v)),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Ada markah (kuiz)'),
        subtitle: const Text('Jika mati, batch ini hanya tinjauan (survey).'),
        value: _scored,
        onChanged: (v) => setState(() => _scored = v),
      ),
      if (editing)
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'draft', child: Text('Draf')),
            DropdownMenuItem(value: 'active', child: Text('Aktif (boleh dijawab)')),
            DropdownMenuItem(value: 'closed', child: Text('Ditutup')),
          ],
          onChanged: (v) => setState(() => _status = v ?? 'draft'),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (_title.text.trim().isEmpty) {
            showMsg(context, 'Tajuk diperlukan.', error: true);
            return;
          }
          widget.onSubmit({
            'title': _title.text.trim(),
            'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            'startAt': _start,
            'endAt': _end,
            'isScored': _scored,
            if (editing) 'status': _status,
          });
        },
        child: Text(widget.submitLabel),
      ),
    ]);
  }
}

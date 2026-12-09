import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../widgets.dart';

/// The form is built entirely from the questions returned by the API (single, multiple, text).
class RespondPage extends StatefulWidget {
  final String token;
  const RespondPage({super.key, required this.token});

  @override
  State<RespondPage> createState() => _RespondPageState();
}

class _RespondPageState extends State<RespondPage> {
  Json? _data;
  String? _error;
  bool _busy = false;
  List<String> _problems = [];

  // questionId -> selected answer ids / text
  final Map<int, Set<int>> _selected = {};
  final Map<int, TextEditingController> _texts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Json.from(await Api.get('/api/respond/${widget.token}'));
      for (final a in (d['answers'] as List)) {
        final qid = a['questionId'] as int;
        _selected[qid] = Set<int>.from(a['answerIds'] as List);
        if (a['text'] != null) _texts[qid] = TextEditingController(text: a['text']);
      }
      for (final q in (d['questions'] as List)) {
        _texts.putIfAbsent(q['id'] as int, () => TextEditingController());
        _selected.putIfAbsent(q['id'] as int, () => <int>{});
      }
      if (!mounted) return;
      setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save(bool submit) async {
    final questions = (_data!['questions'] as List);
    final answers = [
      for (final q in questions)
        {
          'questionId': q['id'],
          'answerIds': _selected[q['id']]!.toList(),
          'text': q['type'] == 'text' ? _texts[q['id']]!.text : null,
        }
    ];

    setState(() {
      _busy = true;
      _problems = [];
    });
    try {
      final res = await Api.put('/api/respond/${widget.token}', {'answers': answers, 'submit': submit});
      if (!mounted) return;
      setState(() => _data!['submission'] = {'status': res['status'], 'submittedAt': res['submittedAt']});
      if (submit) {
        await alertBox(context, icon: 'success', title: 'Terima kasih', text: 'Jawapan anda telah dihantar.');
      } else {
        showMsg(context, 'Draf disimpan.');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _problems = e.errors);
      if (e.errors.isNotEmpty) {
        await alertBox(context, icon: 'warning', title: e.message, lines: e.errors);
      } else {
        showMsg(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text(_data == null ? 'Soal selidik' : _data!['batch']['title']),
        actions: [
          IconButton(tooltip: 'Utama', icon: const Icon(Icons.home), onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false)),
          IconButton(tooltip: 'Log keluar', icon: const Icon(Icons.logout), onPressed: s.logout),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
          : _data == null
              ? const Center(child: CircularProgressIndicator())
              : _form(context),
    );
  }

  Widget _form(BuildContext context) {
    final d = _data!;
    final canEdit = d['canEdit'] == true;
    final questions = d['questions'] as List;
    final submitted = d['submission']?['status'] == 'submitted';

    return Constrained(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (d['batch']['description'] != null && '${d['batch']['description']}'.isNotEmpty)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(d['batch']['description'])),
          Text('Tarikh tutup: ${fmtDate(d['batch']['endAt'])}', style: Theme.of(context).textTheme.bodySmall),
          if (submitted)
            const Card(color: Color(0xFFE8F5E9), child: ListTile(leading: Icon(Icons.check_circle, color: Colors.green), title: Text('Jawapan anda telah dihantar. Anda boleh mengubahnya selagi batch masih dibuka.'))),
          if (!canEdit)
            const Card(color: Color(0xFFFFF3E0), child: ListTile(leading: Icon(Icons.lock), title: Text('Batch ini tidak lagi menerima jawapan.'))),
          if (_problems.isNotEmpty)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final p in _problems) Text('• $p')])),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < questions.length; i++) _question(i, Json.from(questions[i]), canEdit),
          const SizedBox(height: 16),
          if (canEdit)
            Row(children: [
              if (!submitted) OutlinedButton(onPressed: _busy ? null : () => _save(false), child: const Text('Simpan draf')),
              const SizedBox(width: 12),
              FilledButton(onPressed: _busy ? null : () => _save(true), child: Text(submitted ? 'Kemas kini jawapan' : 'Hantar')),
            ]),
        ],
      ),
    );
  }

  Widget _question(int index, Json q, bool canEdit) {
    final qid = q['id'] as int;
    final type = q['type'] as String;
    final options = (q['options'] as List).map((o) => Json.from(o)).toList();

    Widget input;
    if (type == 'text') {
      input = TextField(
        controller: _texts[qid],
        enabled: canEdit,
        minLines: 3,
        maxLines: 8,
        maxLength: 4000,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      );
    } else if (type == 'single') {
      final current = _selected[qid]!.isEmpty ? null : _selected[qid]!.first;
      input = RadioGroup<int>(
        groupValue: current,
        onChanged: (v) {
          if (!canEdit || v == null) return;
          setState(() => _selected[qid] = {v});
        },
        child: Column(children: [
          for (final o in options) RadioListTile<int>(enabled: canEdit, value: o['id'] as int, title: Text(o['text'])),
        ]),
      );
    } else {
      input = Column(children: [
        for (final o in options)
          CheckboxListTile(
            value: _selected[qid]!.contains(o['id']),
            title: Text(o['text']),
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: !canEdit
                ? null
                : (v) => setState(() {
                      if (v == true) {
                        _selected[qid]!.add(o['id'] as int);
                      } else {
                        _selected[qid]!.remove(o['id']);
                      }
                    }),
          ),
      ]);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${index + 1}. ${q['text']}${q['isRequired'] == true ? ' *' : ''}', style: Theme.of(context).textTheme.titleMedium),
          if (type == 'multiple') Text('Pilih satu atau lebih', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          input,
        ]),
      ),
    );
  }
}

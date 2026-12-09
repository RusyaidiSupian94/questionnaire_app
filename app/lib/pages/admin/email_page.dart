import 'package:material_ui/material_ui.dart';

import '../../api.dart';
import '../../widgets.dart';

class EmailPage extends StatelessWidget {
  const EmailPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(children: const [
        TabBar(tabs: [Tab(text: 'Konfigurasi SMTP'), Tab(text: 'Template email'), Tab(text: 'Log')]),
        Expanded(child: TabBarView(children: [_SmtpTab(), _TemplatesTab(), _LogTab()])),
      ]),
    );
  }
}

// ======================================================================= SMTP
class _SmtpTab extends StatelessWidget {
  const _SmtpTab();

  @override
  Widget build(BuildContext context) {
    return LoadBox<Json>(
      load: () async => Json.from(await Api.get('/api/email/config')),
      builder: (context, cfg, reload) => _SmtpForm(cfg: cfg, onSaved: reload),
    );
  }
}

class _SmtpForm extends StatefulWidget {
  final Json cfg;
  final Future<void> Function() onSaved;
  const _SmtpForm({required this.cfg, required this.onSaved});

  @override
  State<_SmtpForm> createState() => _SmtpFormState();
}

class _SmtpFormState extends State<_SmtpForm> {
  late final _host = TextEditingController(text: widget.cfg['smtpHost'] ?? '');
  late final _port = TextEditingController(text: '${widget.cfg['smtpPort'] ?? 587}');
  late final _user = TextEditingController(text: widget.cfg['username'] ?? '');
  final _password = TextEditingController();
  late final _from = TextEditingController(text: widget.cfg['fromEmail'] ?? '');
  late final _fromName = TextEditingController(text: widget.cfg['fromName'] ?? '');
  final _testTo = TextEditingController();
  late bool _tls = widget.cfg['useTls'] ?? true;

  Future<void> _save() async {
    final res = await guard(context, () => Api.put('/api/email/config', {
          'smtpHost': _host.text.trim(),
          'smtpPort': int.tryParse(_port.text.trim()) ?? 0,
          'username': _user.text.trim(),
          'password': _password.text,
          'fromEmail': _from.text.trim(),
          'fromName': _fromName.text.trim(),
          'useTls': _tls,
        }));
    if (res != null && mounted) {
      _password.clear();
      showMsg(context, 'Konfigurasi disimpan.');
      await widget.onSaved();
    }
  }

  Future<void> _test() async {
    final res = await guard(context, () => Api.post('/api/email/test', {'to': _testTo.text.trim()}));
    if (res != null && mounted) showMsg(context, '${res['message']}');
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = widget.cfg['hasPassword'] == true;
    return Constrained(
      maxWidth: 560,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _host, decoration: const InputDecoration(labelText: 'SMTP host', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Port (587 STARTTLS / 465 SSL)', border: OutlineInputBorder())),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Guna TLS/SSL'), value: _tls, onChanged: (v) => setState(() => _tls = v)),
        TextField(controller: _user, decoration: const InputDecoration(labelText: 'Username (kosongkan jika tiada auth)', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: InputDecoration(labelText: 'Kata laluan', helperText: hasPassword ? 'Kosongkan untuk kekalkan kata laluan sedia ada' : null, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(controller: _from, decoration: const InputDecoration(labelText: 'Email penghantar', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _fromName, decoration: const InputDecoration(labelText: 'Nama penghantar', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
        const Divider(height: 40),
        Text('Hantar email ujian', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: _testTo, decoration: const InputDecoration(labelText: 'Ke alamat', border: OutlineInputBorder(), isDense: true))),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: _test, child: const Text('Hantar ujian')),
        ]),
        const SizedBox(height: 8),
        const Text('Simpan konfigurasi dahulu sebelum menguji.', style: TextStyle(fontSize: 12)),
      ]),
    );
  }
}

// ======================================================================= templates
class _TemplatesTab extends StatefulWidget {
  const _TemplatesTab();

  @override
  State<_TemplatesTab> createState() => _TemplatesTabState();
}

class _TemplatesTabState extends State<_TemplatesTab> {
  static const _types = {
    'invite': 'Jemputan',
    'reminder': 'Peringatan',
    'thanks': 'Terima kasih',
    'set_password': 'Tetapan kata laluan (default sahaja)',
  };

  List<Json> _batches = [];
  List<Json> _contents = [];
  int? _batchId;
  String _type = 'invite';
  final _subject = TextEditingController();
  final _body = TextEditingController();
  Json? _override;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final b = await guard(context, () => Api.get('/api/batches'));
    _batches = ((b as List?) ?? []).map((e) => Json.from(e)).toList();
    await _loadContents();
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _loadContents() async {
    final list = await guard(context, () => Api.get('/api/email/contents', query: {'batchId': _batchId}));
    _contents = ((list as List?) ?? []).map((e) => Json.from(e)).toList();
    _apply();
  }

  void _apply() {
    final def = _contents.where((c) => c['batchId'] == null && c['type'] == _type).firstOrNull;
    _override = _batchId == null ? null : _contents.where((c) => c['batchId'] == _batchId && c['type'] == _type).firstOrNull;
    final src = _override ?? def;
    _subject.text = src?['subject'] ?? '';
    _body.text = src?['body'] ?? '';
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final res = await guard(context, () => Api.put('/api/email/contents', {
          'batchId': _type == 'set_password' ? null : _batchId,
          'type': _type,
          'subject': _subject.text,
          'body': _body.text,
        }));
    if (res != null && mounted) {
      showMsg(context, 'Template disimpan.');
      await _loadContents();
    }
  }

  Future<void> _removeOverride() async {
    if (_override == null || !await confirmDialog(context, 'Buang template khas batch ini dan guna default?', okLabel: 'Buang', danger: true)) return;
    if (!mounted) return;
    final res = await guard(context, () => Api.delete('/api/email/contents/${_override!['id']}'));
    if (res != null && mounted) await _loadContents();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Center(child: CircularProgressIndicator());
    final isDefaultOnly = _type == 'set_password';
    final usingOverride = _override != null;
    return Constrained(
      maxWidth: 760,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<int?>(
              initialValue: isDefaultOnly ? null : _batchId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Untuk', border: OutlineInputBorder(), isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('Default (semua batch)')),
                for (final b in _batches) DropdownMenuItem(value: b['id'] as int, child: Text('Batch: ${b['title']}')),
              ],
              onChanged: isDefaultOnly
                  ? null
                  : (v) async {
                      _batchId = v;
                      await _loadContents();
                    },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Jenis', border: OutlineInputBorder(), isDense: true),
              items: [for (final e in _types.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) {
                _type = v ?? 'invite';
                if (_type == 'set_password') _batchId = null;
                _apply();
              },
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          isDefaultOnly || _batchId == null
              ? 'Mengedit template default.'
              : usingOverride
                  ? 'Template khas untuk batch ini.'
                  : 'Batch ini guna template default. Menyimpan akan mencipta template khas batch.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        TextField(controller: _subject, decoration: const InputDecoration(labelText: 'Subjek', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _body, minLines: 8, maxLines: 16, decoration: const InputDecoration(labelText: 'Kandungan (HTML)', alignLabelWithHint: true, border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Text(
          _type == 'set_password' ? 'Pembolehubah: {{name}}, {{link}}' : 'Pembolehubah: {{name}}, {{batch_title}}, {{end_at}}, {{link}}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Row(children: [
          FilledButton(onPressed: _save, child: const Text('Simpan')),
          const SizedBox(width: 12),
          if (usingOverride) OutlinedButton(onPressed: _removeOverride, child: const Text('Guna default semula')),
        ]),
      ]),
    );
  }
}

// ======================================================================= logs
class _LogTab extends StatelessWidget {
  const _LogTab();

  @override
  Widget build(BuildContext context) {
    return LoadBox<List<dynamic>>(
      load: () async => (await Api.get('/api/email/logs')) as List<dynamic>,
      builder: (context, list, reload) {
        if (list.isEmpty) return const Center(child: Text('Belum ada log email.'));
        return Constrained(
          child: RefreshIndicator(
            onRefresh: reload,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              itemBuilder: (c, i) {
                final l = Json.from(list[i]);
                return ListTile(
                  dense: true,
                  leading: StatusChip(l['status']),
                  title: Text('${l['to']}  •  ${l['type']}'),
                  subtitle: Text(l['error'] == null ? fmtDate(l['sentAt']) : '${fmtDate(l['sentAt'])}  •  ${l['error']}'),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

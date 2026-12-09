import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'swal.dart';

/// Small SweetAlert2 toast (top right). Falls back to a SnackBar if SweetAlert2 is not loaded.
void showMsg(BuildContext context, String message, {bool error = false}) {
  swalFire({
    'toast': true,
    'position': 'top-end',
    'icon': error ? 'error' : 'success',
    'title': message,
    'showConfirmButton': false,
    'timer': error ? 5000 : 3000,
    'timerProgressBar': true,
  }).catchError((Object _) {
    if (!context.mounted) return const SwalResult();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
    return const SwalResult();
  });
}

/// Centered SweetAlert2 popup with an OK button. [icon]: success | error | warning | info | question.
Future<void> alertBox(
  BuildContext context, {
  required String title,
  String? text,
  List<String> lines = const [],
  String icon = 'info',
}) async {
  final html = StringBuffer();
  if (text != null) html.write('<p>${swalEscape(text)}</p>');
  if (lines.isNotEmpty) {
    html.write('<ul style="text-align:left;font-size:0.9em">');
    for (final l in lines) {
      html.write('<li>${swalEscape(l)}</li>');
    }
    html.write('</ul>');
  }
  try {
    await swalFire({'icon': icon, 'title': title, 'html': html.toString(), 'confirmButtonText': 'OK'});
  } catch (_) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text([?text, ...lines].join('\n')),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  }
}

/// Runs [action]; on API failure shows the message and returns null.
Future<T?> guard<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } on ApiException catch (e) {
    if (context.mounted) showMsg(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) showMsg(context, 'Ralat: $e', error: true);
  }
  return null;
}

/// SweetAlert2 confirmation. Use [danger] for deletes: warning icon, red button, and Cancel is the default focus.
Future<bool> confirmDialog(BuildContext context, String message, {String okLabel = 'Ya', bool danger = false}) async {
  try {
    final r = await swalFire({
      'title': message,
      'icon': danger ? 'warning' : 'question',
      'showCancelButton': true,
      'confirmButtonText': okLabel,
      'cancelButtonText': 'Batal',
      'reverseButtons': true,
      'focusCancel': danger,
      if (danger) 'confirmButtonColor': '#d33',
    });
    return r.confirmed;
  } catch (_) {
    if (!context.mounted) return false;
    return _flutterConfirm(context, message, okLabel);
  }
}

Future<bool> _flutterConfirm(BuildContext context, String message, String okLabel) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(okLabel)),
      ],
    ),
  );
  return res ?? false;
}

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(dynamic iso) {
  if (iso == null) return '-';
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '-';
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Loads data once, shows a spinner / error with retry, and hands a reload callback to the builder.
class LoadBox<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  const LoadBox({super.key, required this.load, required this.builder});

  @override
  State<LoadBox<T>> createState() => _LoadBoxState<T>();
}

class _LoadBoxState<T> extends State<LoadBox<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  bool _hasData = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _loading = !_hasData;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _hasData = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$_error', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: _run, child: const Text('Cuba lagi')),
        ]),
      );
    }
    return widget.builder(context, _data as T, _run);
  }
}

/// Centers content and limits its width so forms stay readable on wide screens.
class Constrained extends StatelessWidget {
  final double maxWidth;
  final Widget child;
  const Constrained({super.key, this.maxWidth = 900, required this.child});

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}

/// Read-only field that opens date + time pickers. Value is a UTC ISO string or null.
class DateTimeField extends StatelessWidget {
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  const DateTimeField({super.key, required this.label, required this.value, required this.onChanged});

  Future<void> _pick(BuildContext context) async {
    final current = DateTime.tryParse(value ?? '')?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null) return;
    onChanged(DateTime(date.year, date.month, date.day, time.hour, time.minute).toUtc().toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pick(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: value == null
              ? const Icon(Icons.event)
              : IconButton(icon: const Icon(Icons.clear), onPressed: () => onChanged(null)),
        ),
        child: Text(value == null ? '-' : fmtDate(value)),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});

  static const _labels = {
    'draft': 'Draf',
    'active': 'Aktif',
    'closed': 'Ditutup',
    'not_started': 'Belum mula',
    'submitted': 'Dihantar',
    'sent': 'Dihantar',
    'failed': 'Gagal',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (status) {
      'active' || 'submitted' || 'sent' => Colors.green,
      'closed' => Colors.grey,
      'failed' => scheme.error,
      _ => Colors.orange,
    };
    return Chip(
      label: Text(_labels[status] ?? status, style: const TextStyle(fontSize: 12)),
      backgroundColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      visualDensity: VisualDensity.compact,
    );
  }
}

Future<void> showChangePasswordDialog(BuildContext context) async {
  final current = TextEditingController();
  final next = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Tukar kata laluan'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: true, decoration: const InputDecoration(labelText: 'Kata laluan semasa')),
          TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'Kata laluan baru (min 8 aksara)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
        FilledButton(
          onPressed: () async {
            final ok = await guard(c, () => Api.post('/api/auth/change-password',
                {'currentPassword': current.text, 'newPassword': next.text}));
            if (ok != null && c.mounted) {
              Navigator.pop(c);
              if (context.mounted) showMsg(context, 'Kata laluan dikemas kini.');
            }
          },
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
}

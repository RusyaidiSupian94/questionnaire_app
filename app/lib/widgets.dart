import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';

/// Shows a SnackBar. Errors use the theme's error colour and stay a little longer.
void showMsg(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    duration: Duration(seconds: error ? 5 : 3),
    behavior: SnackBarBehavior.floating,
    width: 420,
  ));
}

/// Dialog with an OK button for results that need more than a SnackBar (for example a list of problems).
Future<void> alertBox(
  BuildContext context, {
  required String title,
  String? text,
  List<String> lines = const [],
  String icon = 'info',
}) async {
  final (iconData, color) = switch (icon) {
    'success' => (Icons.check_circle, context.appColors.success),
    'error' => (Icons.error, Theme.of(context).colorScheme.error),
    'warning' => (Icons.warning_amber_rounded, context.appColors.warning),
    _ => (Icons.info, context.appColors.info),
  };
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(iconData, color: color, size: 40),
      title: Text(title, textAlign: TextAlign.center),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (text != null) Text(text),
            for (final l in lines) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $l', style: const TextStyle(fontSize: 13))),
          ]),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
    ),
  );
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

/// Confirmation dialog. With [danger] (deletes) the confirm button is red.
Future<bool> confirmDialog(BuildContext context, String message, {String okLabel = 'Ya', bool danger = false}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(danger ? Icons.warning_amber_rounded : Icons.help_outline, color: danger ? c.appColors.warning : null, size: 36),
      content: Text(message, textAlign: TextAlign.center),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(autofocus: danger, onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error, foregroundColor: Theme.of(c).colorScheme.onError) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(okLabel),
        ),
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
      'active' || 'submitted' || 'sent' => context.appColors.success,
      'closed' => scheme.onSurfaceVariant,
      'failed' => scheme.error,
      _ => context.appColors.warning,
    };
    return Chip(
      label: Text(_labels[status] ?? status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}

enum NoticeKind { success, warning, info }

/// Coloured banner for page-level messages. Colours come from the theme.
class Notice extends StatelessWidget {
  final NoticeKind kind;
  final String text;
  const Notice({super.key, required this.kind, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final (bg, fg, icon) = switch (kind) {
      NoticeKind.success => (c.successContainer, c.success, Icons.check_circle_outline),
      NoticeKind.warning => (c.warningContainer, c.warning, Icons.lock_outline),
      NoticeKind.info => (c.infoContainer, c.info, Icons.info_outline),
    };
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppTheme.radius)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w500))),
      ]),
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

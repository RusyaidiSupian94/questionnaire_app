import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../widgets.dart';

/// Opened from the "set your password" email: /#/set-password/"token"
class SetPasswordPage extends StatefulWidget {
  final String token;
  const SetPasswordPage({super.key, required this.token});

  @override
  State<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends State<SetPasswordPage> {
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;

  Future<void> _submit() async {
    if (_pw.text != _confirm.text) {
      showMsg(context, 'Kata laluan tidak sepadan.', error: true);
      return;
    }
    setState(() => _busy = true);
    final res = await guard(context, () => Api.post('/api/auth/set-password', {'token': widget.token, 'password': _pw.text}));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = res != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _done
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.check_circle, color: Colors.green, size: 48),
                      const SizedBox(height: 12),
                      const Text('Kata laluan telah ditetapkan.'),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false),
                        child: const Text('Ke halaman log masuk'),
                      ),
                    ])
                  : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Tetapkan kata laluan', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                      const SizedBox(height: 20),
                      TextField(controller: _pw, obscureText: true, decoration: const InputDecoration(labelText: 'Kata laluan baru (min 8 aksara)', border: OutlineInputBorder())),
                      const SizedBox(height: 12),
                      TextField(controller: _confirm, obscureText: true, onSubmitted: (_) => _submit(), decoration: const InputDecoration(labelText: 'Sahkan kata laluan', border: OutlineInputBorder())),
                      const SizedBox(height: 20),
                      FilledButton(onPressed: _busy ? null : _submit, child: const Text('Simpan')),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin/admins_page.dart';
import 'admin/batches_page.dart';
import 'admin/email_page.dart';
import 'admin/employees_page.dart';
import 'admin/lookups_page.dart';
import 'admin/reports_page.dart';
import 'my_batches_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    if (s.isAdmin) return const AdminShell();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Soal Selidik Saya'),
        actions: [
          Center(child: Text(s.name)),
          const ThemeToggleButton(),
          IconButton(tooltip: 'Tukar kata laluan', icon: const Icon(Icons.key), onPressed: () => showChangePasswordDialog(context)),
          IconButton(tooltip: 'Log keluar', icon: const Icon(Icons.logout), onPressed: s.logout),
        ],
      ),
      body: const MyBatchesPage(),
    );
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final Widget Function() build;
  final bool superOnly;
  const _NavItem(this.label, this.icon, this.build, {this.superOnly = false});
}

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  late final List<_NavItem> _items = [
    _NavItem('Batch & Soalan', Icons.quiz, () => const BatchesPage()),
    _NavItem('Laporan', Icons.bar_chart, () => const ReportsPage()),
    _NavItem('Employee', Icons.people, () => const EmployeesPage()),
    _NavItem('Department & Position', Icons.account_tree, () => const LookupsPage()),
    _NavItem('Admin', Icons.admin_panel_settings, () => const AdminsPage(), superOnly: true),
    _NavItem('Email', Icons.email, () => const EmailPage()),
    _NavItem('Soal selidik saya', Icons.assignment_ind, () => const MyBatchesPage()),
  ].where((i) => !i.superOnly || Session.instance.isSuperAdmin).toList();

  Widget _menu({required bool inDrawer}) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Row(children: [
            Icon(Icons.fact_check_outlined, color: scheme.primary),
            const SizedBox(width: 10),
            Text('Soal Selidik', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ]),
        ),
        for (var i = 0; i < _items.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: ListTile(
              dense: true,
              leading: Icon(_items[i].icon, size: 20),
              title: Text(_items[i].label, style: TextStyle(fontWeight: i == _index ? FontWeight.w600 : FontWeight.w500)),
              selected: i == _index,
              onTap: () {
                setState(() => _index = i);
                if (inDrawer) Navigator.pop(context);
              },
            ),
          ),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
        ListTile(
          dense: true,
          leading: const Icon(Icons.key, size: 20),
          title: const Text('Tukar kata laluan'),
          onTap: () => showChangePasswordDialog(context),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.logout, size: 20),
          title: const Text('Log keluar'),
          onTap: Session.instance.logout,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final scheme = Theme.of(context).colorScheme;
    final page = KeyedSubtree(key: ValueKey(_index), child: _items[_index].build());
    final title = Text(_items[_index].label);

    if (wide) {
      return Scaffold(
        appBar: AppBar(
          title: title,
          actions: [
            const ThemeToggleButton(),
            Padding(padding: const EdgeInsets.only(left: 8, right: 20), child: Center(child: Text(Session.instance.name))),
          ],
        ),
        body: Row(children: [
          Container(
            width: 248,
            decoration: BoxDecoration(color: scheme.surface, border: Border(right: BorderSide(color: scheme.outlineVariant))),
            child: _menu(inDrawer: false),
          ),
          Expanded(child: page),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: title, actions: const [ThemeToggleButton()]),
      drawer: Drawer(child: SafeArea(child: _menu(inDrawer: true))),
      body: page,
    );
  }
}
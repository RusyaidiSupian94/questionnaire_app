import 'package:material_ui/material_ui.dart';

import '../api.dart';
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
    return ListView(
      children: [
        for (var i = 0; i < _items.length; i++)
          ListTile(
            leading: Icon(_items[i].icon),
            title: Text(_items[i].label),
            selected: i == _index,
            onTap: () {
              setState(() => _index = i);
              if (inDrawer) Navigator.pop(context);
            },
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.key),
          title: const Text('Tukar kata laluan'),
          onTap: () => showChangePasswordDialog(context),
        ),
        ListTile(leading: const Icon(Icons.logout), title: const Text('Log keluar'), onTap: Session.instance.logout),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final page = KeyedSubtree(key: ValueKey(_index), child: _items[_index].build());
    final title = Text(_items[_index].label);

    if (wide) {
      return Scaffold(
        appBar: AppBar(title: title, actions: [Padding(padding: const EdgeInsets.only(right: 16), child: Center(child: Text(Session.instance.name)))]),
        body: Row(children: [
          SizedBox(width: 240, child: _menu(inDrawer: false)),
          const VerticalDivider(width: 1),
          Expanded(child: page),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: title),
      drawer: Drawer(child: SafeArea(child: _menu(inDrawer: true))),
      body: page,
    );
  }
}

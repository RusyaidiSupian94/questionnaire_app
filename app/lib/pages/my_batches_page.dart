import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../widgets.dart';

/// Batches the logged-in employee was invited to.
class MyBatchesPage extends StatelessWidget {
  const MyBatchesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LoadBox<List<dynamic>>(
      load: () async => (await Api.get('/api/respond/mine')) as List<dynamic>,
      builder: (context, list, reload) {
        if (list.isEmpty) return const Center(child: Text('Tiada soal selidik untuk anda buat masa ini.'));
        return RefreshIndicator(
          onRefresh: reload,
          child: Constrained(
            maxWidth: 700,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              itemBuilder: (c, i) {
                final b = Json.from(list[i]);
                final canEdit = b['canEdit'] == true;
                final status = b['status'] as String;
                return Card(
                  child: ListTile(
                    title: Text(b['title']),
                    subtitle: Text('Tarikh tutup: ${fmtDate(b['endAt'])}'),
                    leading: StatusChip(status),
                    trailing: FilledButton(
                      onPressed: () => Navigator.of(context).pushNamed('/respond/${b['token']}').then((_) => reload()),
                      child: Text(!canEdit ? 'Lihat' : status == 'submitted' ? 'Ubah' : 'Jawab'),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

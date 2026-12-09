import 'package:material_ui/material_ui.dart';

import '../../api.dart';
import '../../widgets.dart';

/// Reports follow the batch's own questions, so the content changes with whatever the admin created.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  List<Json> _batches = [];
  List<Json> _departments = [];
  List<Json> _positions = [];
  bool _ready = false;

  int? _batchId;
  int? _dept;
  int? _pos;
  bool _includeDrafts = false;
  int _key = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    List<Json> toList(dynamic x) => ((x as List?) ?? []).map((e) => Json.from(e)).toList();
    _batches = toList(await guard(context, () => Api.get('/api/batches')));
    _departments = toList(await guard(context, () => Api.get('/api/departments')));
    _positions = toList(await guard(context, () => Api.get('/api/positions')));
    if (_batches.isNotEmpty) _batchId = _batches.first['id'] as int;
    if (mounted) setState(() => _ready = true);
  }

  Map<String, dynamic> get _query => {
        'departmentId': _dept,
        'positionId': _pos,
        'status': _includeDrafts ? 'all' : 'submitted',
      };

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Center(child: CircularProgressIndicator());
    if (_batches.isEmpty) return const Center(child: Text('Belum ada batch.'));

    return DefaultTabController(
      length: 2,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<int>(
                initialValue: _batchId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Batch', border: OutlineInputBorder(), isDense: true),
                items: [for (final b in _batches) DropdownMenuItem(value: b['id'] as int, child: Text(b['title']))],
                onChanged: (v) => setState(() {
                  _batchId = v;
                  _key++;
                }),
              ),
            ),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<int?>(
                initialValue: _dept,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Department', border: OutlineInputBorder(), isDense: true),
                items: [const DropdownMenuItem(value: null, child: Text('Semua')), for (final d in _departments) DropdownMenuItem(value: d['id'] as int, child: Text(d['name']))],
                onChanged: (v) => setState(() {
                  _dept = v;
                  _key++;
                }),
              ),
            ),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<int?>(
                initialValue: _pos,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Position', border: OutlineInputBorder(), isDense: true),
                items: [const DropdownMenuItem(value: null, child: Text('Semua')), for (final p in _positions) DropdownMenuItem(value: p['id'] as int, child: Text(p['name']))],
                onChanged: (v) => setState(() {
                  _pos = v;
                  _key++;
                }),
              ),
            ),
            FilterChip(
              label: const Text('Termasuk draf'),
              selected: _includeDrafts,
              onSelected: (v) => setState(() {
                _includeDrafts = v;
                _key++;
              }),
            ),
          ]),
        ),
        const TabBar(tabs: [Tab(text: 'Ringkasan'), Tab(text: 'Jawapan individu')]),
        Expanded(
          child: TabBarView(children: [
            _SummaryView(key: ValueKey('s$_key$_batchId'), batchId: _batchId!, query: _query),
            _ResponsesView(key: ValueKey('r$_key$_batchId'), batchId: _batchId!, query: _query),
          ]),
        ),
      ]),
    );
  }
}

class _SummaryView extends StatelessWidget {
  final int batchId;
  final Map<String, dynamic> query;
  const _SummaryView({super.key, required this.batchId, required this.query});

  @override
  Widget build(BuildContext context) {
    return LoadBox<Json>(
      load: () async => Json.from(await Api.get('/api/reports/batches/$batchId/summary', query: query)),
      builder: (context, r, reload) {
        final questions = (r['questions'] as List).map((e) => Json.from(e)).toList();
        final score = r['score'] == null ? null : Json.from(r['score']);
        return Constrained(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 12, runSpacing: 12, children: [
              _stat(context, 'Dijemput', '${r['invited']}'),
              _stat(context, 'Dihantar', '${r['submitted']}'),
              _stat(context, 'Kadar respons', '${r['responseRate']}%'),
              if (score != null) _stat(context, 'Purata markah', '${score['average']}', sub: 'min ${score['min']} • maks ${score['max']}'),
            ]),
            const SizedBox(height: 16),
            for (var i = 0; i < questions.length; i++) _question(context, i, questions[i]),
          ]),
        );
      },
    );
  }

  Widget _stat(BuildContext context, String label, String value, {String? sub}) {
    return SizedBox(
      width: 180,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            if (sub != null) Text(sub, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }

  Widget _question(BuildContext context, int i, Json q) {
    final details = Json.from(q['details']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${i + 1}. ${q['text']}', style: Theme.of(context).textTheme.titleMedium),
          Text('${q['respondents']} responden', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (q['type'] == 'text')
            for (final t in (details['texts'] as List))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('• ${t['text']}  — ${t['employee']}${t['department'] != null ? ' (${t['department']})' : ''}'),
              )
          else
            for (final o in (details['options'] as List))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(width: 200, child: Text('${o['text']}${o['isCorrect'] == true ? ' ✓' : ''}', overflow: TextOverflow.ellipsis)),
                  Expanded(child: LinearProgressIndicator(value: ((o['percent'] as num) / 100).toDouble(), minHeight: 10)),
                  SizedBox(width: 90, child: Text('  ${o['count']} (${o['percent']}%)')),
                ]),
              ),
        ]),
      ),
    );
  }
}

class _ResponsesView extends StatelessWidget {
  final int batchId;
  final Map<String, dynamic> query;
  const _ResponsesView({super.key, required this.batchId, required this.query});

  @override
  Widget build(BuildContext context) {
    return LoadBox<Json>(
      load: () async => Json.from(await Api.get('/api/reports/batches/$batchId/responses', query: query)),
      builder: (context, r, reload) {
        final columns = (r['columns'] as List).map((e) => Json.from(e)).toList();
        final rows = (r['rows'] as List).map((e) => Json.from(e)).toList();
        final scored = r['batch']['isScored'] == true;
        if (rows.isEmpty) return const Center(child: Text('Tiada jawapan untuk penapis ini.'));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('No')),
                const DataColumn(label: Text('Nama')),
                const DataColumn(label: Text('Department')),
                const DataColumn(label: Text('Position')),
                const DataColumn(label: Text('Status')),
                const DataColumn(label: Text('Dihantar')),
                if (scored) const DataColumn(label: Text('Markah'), numeric: true),
                for (final c in columns) DataColumn(label: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(c['text'], overflow: TextOverflow.ellipsis))),
              ],
              rows: [
                for (final row in rows)
                  DataRow(cells: [
                    DataCell(Text(row['employeeNo'])),
                    DataCell(Text(row['name'])),
                    DataCell(Text(row['department'] ?? '-')),
                    DataCell(Text(row['position'] ?? '-')),
                    DataCell(StatusChip(row['status'])),
                    DataCell(Text(fmtDate(row['submittedAt']))),
                    if (scored) DataCell(Text('${row['totalScore'] ?? '-'}')),
                    for (final c in columns)
                      DataCell(ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text('${(row['answers'] as Map)['${c['questionId']}'] ?? ''}', overflow: TextOverflow.ellipsis, maxLines: 2),
                      )),
                  ]),
              ],
            ),
          ),
        );
      },
    );
  }
}

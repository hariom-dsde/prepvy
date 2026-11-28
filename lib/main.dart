import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'models/drive_model.dart';
import 'screens/daily_sprint_screen.dart';
import 'screens/mock_interview_screen.dart';
import 'services/interview_api.dart';
import 'widgets/scorecard_view.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('prepvy_drives');
  await Hive.openBox(InterviewApi.scorecardBoxName);
  await Hive.openBox(InterviewApi.sprintBoxName);
  runApp(const PrepvyApp());
}

class PrepvyApp extends StatelessWidget {
  const PrepvyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prepvy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF58A6FF),
          secondary: Color(0xFF3FB950),
          surface: Color(0xFF161B22),
        ),
        cardColor: const Color(0xFF161B22),
      ),
      home: const PrepvyDashboard(),
    );
  }
}

class PrepvyDashboard extends StatefulWidget {
  const PrepvyDashboard({super.key});

  @override
  State<PrepvyDashboard> createState() => _PrepvyDashboardState();
}

class _PrepvyDashboardState extends State<PrepvyDashboard> {
  final Box _box = Hive.box('prepvy_drives');
  final List<String> _stages = ['Applied', 'OA', 'Technical', 'HR', 'Offer'];

  List<DriveModel> get _drives => _box.values
      .map((e) => DriveModel.fromMap(Map<dynamic, dynamic>.from(e)))
      .toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return 'Recent';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return 'Recent';
    final local = dt.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '${local.day}/${local.month}/${local.year} • $hour:$min';
  }

  Color _stageColor(String stage) {
    switch (stage) {
      case 'Offer':
        return const Color(0xFF3FB950);
      case 'Technical':
      case 'HR':
        return const Color(0xFFD29922);
      case 'OA':
        return const Color(0xFF58A6FF);
      default:
        return Colors.white70;
    }
  }

  void _addDriveDialog() {
    final companyCtrl = TextEditingController();
    final roleCtrl = TextEditingController();
    final ctcCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Log Placement Drive'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: companyCtrl,
              decoration: const InputDecoration(
                labelText: 'Company (e.g. Infosys, TCS, Razorpay)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: roleCtrl,
              decoration: const InputDecoration(
                labelText: 'Role (e.g. SDE-1, Data Analyst)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctcCtrl,
              decoration: const InputDecoration(labelText: 'Package (LPA)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (companyCtrl.text.trim().isEmpty) return;
              final id = DateTime.now().millisecondsSinceEpoch.toString();
              final drive = DriveModel(
                id: id,
                company: companyCtrl.text.trim(),
                role: roleCtrl.text.trim().isEmpty ? 'SDE' : roleCtrl.text.trim(),
                ctcLpa: ctcCtrl.text.trim().isEmpty ? '-' : ctcCtrl.text.trim(),
                stage: 'Applied',
                updatedAt: DateTime.now(),
              );
              _box.put(id, drive.toMap());
              setState(() {});
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _cycleStage(DriveModel drive) {
    final nextIdx = (_stages.indexOf(drive.stage) + 1) % _stages.length;
    final updated = DriveModel(
      id: drive.id,
      company: drive.company,
      role: drive.role,
      ctcLpa: drive.ctcLpa,
      stage: _stages[nextIdx],
      updatedAt: DateTime.now(),
    );
    _box.put(drive.id, updated.toMap());
    setState(() {});
  }

  void _deleteDrive(String id) {
    _box.delete(id);
    setState(() {});
  }

  Future<void> _deleteScorecard(String id) async {
    await InterviewApi.deleteScorecard(id);
    if (mounted) setState(() {});
  }

  void _showSavedScorecardDetails(ScorecardMap card) {
    final awayCount = (card['look_away_count'] as num?)?.toInt() ?? 0;
    final roundsCount = (card['total_rounds'] as num?)?.toInt() ?? 0;
    final subtitle =
        '${_formatDate(card['created_at'] as String?)} • $roundsCount rounds • $awayCount look-away warnings';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0D1117),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        maxChildSize: 0.94,
        minChildSize: 0.5,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            ScorecardView(scorecard: card, subtitle: subtitle),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final drives = _drives;
    final scorecards = InterviewApi.getSavedScorecards();
    final sprintStats = InterviewApi.getSprintStats();
    final int streak = (sprintStats['streak'] as num?)?.toInt() ?? 0;
    final bool doneToday = sprintStats['completed_today'] == true;
    final offersCount = drives.where((d) => d.stage == 'Offer').length;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1117),
        elevation: 0,
        title: const Text(
          'Prepvy',
          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.4),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addDriveDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Drive'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Active Drives',
                      value: '${drives.length}',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Offers',
                      value: '$offersCount',
                      accent: const Color(0xFF3FB950),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Mock Rounds',
                      value: '${scorecards.length}',
                      accent: const Color(0xFF58A6FF),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Sprint Streak',
                      value: '${streak}d',
                      accent: const Color(0xFFD29922),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: doneToday
                        ? const Color(0xFF3FB950)
                        : const Color(0xFF30363D),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Daily 5-Question Technical Sprint',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (doneToday
                                    ? const Color(0xFF3FB950)
                                    : const Color(0xFFD29922))
                                .withOpacity(0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            doneToday ? 'Done Today' : 'Pending Today',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: doneToday
                                  ? const Color(0xFF3FB950)
                                  : const Color(0xFFD29922),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '5 rapid placement-level MCQs across Python, SQL, ML, and System Design with instant explanations and streak tracking.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const DailySprintScreen(),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.flash_on, size: 18),
                      label: Text(
                        doneToday
                            ? 'Practice Another Sprint'
                            : 'Start Daily Sprint',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Mock Interviewer (RAG + Vision + Voice)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Upload your resume or paste a JD to practice live voice technical rounds with webcam focus tracking and an end-of-session scorecard.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MockInterviewScreen(),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.bolt, size: 18),
                      label: const Text('Start Mock Round'),
                    ),
                  ],
                ),
              ),
              if (scorecards.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  'Past Interview Scorecards (${scorecards.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                ...scorecards.map((sc) {
                  final id = (sc['id'] as String?) ?? '';
                  final avg = sc['average_score'] ?? '-';
                  final roundsCount = sc['total_rounds'] ?? 0;
                  final awayCount =
                      (sc['look_away_count'] as num?)?.toInt() ?? 0;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Color(0xFF30363D)),
                    ),
                    child: ListTile(
                      onTap: () => _showSavedScorecardDetails(sc),
                      title: Text(
                        '${sc['role'] ?? 'Mock Interview'}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${_formatDate(sc['created_at'] as String?)} • $roundsCount rounds • $awayCount warnings • Tap to inspect',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3FB950).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '$avg / 10',
                              style: const TextStyle(
                                color: Color(0xFF3FB950),
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          if (id.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => _deleteScorecard(id),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
              const SizedBox(height: 24),
              Text(
                'Company Tracker (${drives.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if (drives.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Text(
                      'No drives logged yet. Tap + Add Drive to log your first company.',
                      style: TextStyle(color: Colors.white54),
                    ),
                  ),
                )
              else
                ...drives.map(
                  (d) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Color(0xFF30363D)),
                    ),
                    child: ListTile(
                      title: Text(
                        '${d.company} • ${d.role}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Package: ${d.ctcLpa} LPA • Tap badge to advance round',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ActionChip(
                            label: Text(
                              d.stage,
                              style: TextStyle(
                                color: _stageColor(d.stage),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () => _cycleStage(d),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => _deleteDrive(d.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color? accent;

  const _StatCard({
    required this.label,
    required this.value,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: accent ?? Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
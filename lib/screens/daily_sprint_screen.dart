import 'package:flutter/material.dart';
import '../services/interview_api.dart';

class DailySprintScreen extends StatefulWidget {
  const DailySprintScreen({super.key});

  @override
  State<DailySprintScreen> createState() => _DailySprintScreenState();
}

class _DailySprintScreenState extends State<DailySprintScreen> {
  final List<String> _topics = [
    'Mixed (Python, SQL, ML & System Design)',
    'Python & Data Structures',
    'SQL & Data Engineering Pipelines',
    'Machine Learning & Generative AI',
    'Backend APIs & System Design',
  ];

  String _selectedTopic = 'Mixed (Python, SQL, ML & System Design)';
  bool _loading = false;
  List<ScorecardMap> _questions = [];
  int _currentIndex = 0;
  int? _selectedOption;
  bool _answeredCurrent = false;
  int _score = 0;
  bool _completed = false;
  int _updatedStreak = 0;

  Future<void> _startSprint() async {
    setState(() {
      _loading = true;
      _questions = [];
      _currentIndex = 0;
      _selectedOption = null;
      _answeredCurrent = false;
      _score = 0;
      _completed = false;
    });

    try {
      final data = await InterviewApi.fetchDailySprint(topic: _selectedTopic);
      final rawList = (data['questions'] as List?) ?? [];
      final parsed = rawList.map((e) => ScorecardMap.from(e as Map)).toList();

      if (parsed.isEmpty) {
        _showSnack('No questions returned. Try again.');
        return;
      }

      setState(() => _questions = parsed);
    } catch (e) {
      _showSnack('Failed to load sprint: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _submitChoice() {
    if (_selectedOption == null || _answeredCurrent) return;
    final currentQ = _questions[_currentIndex];
    final correctIdx = (currentQ['correct_index'] as num?)?.toInt() ?? 0;

    setState(() {
      _answeredCurrent = true;
      if (_selectedOption == correctIdx) {
        _score++;
      }
    });
  }

  Future<void> _nextStep() async {
    if (_currentIndex + 1 < _questions.length) {
      setState(() {
        _currentIndex++;
        _selectedOption = null;
        _answeredCurrent = false;
      });
      return;
    }

    setState(() => _loading = true);
    try {
      final stats = await InterviewApi.recordSprintResult(
        topic: _selectedTopic,
        score: _score,
        total: _questions.length,
      );
      setState(() {
        _updatedStreak = (stats['streak'] as num?)?.toInt() ?? 1;
        _completed = true;
      });
    } catch (e) {
      _showSnack('Could not save streak: $e');
      setState(() => _completed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _buildTopicPicker() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Daily 5-Question Technical Sprint',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Sharpen debugging, query optimization, and architecture instincts in 5 rapid questions to keep your daily streak alive.',
            style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          const Text(
            'Select Focus Track',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _topics.map((t) {
              final selected = t == _selectedTopic;
              return ChoiceChip(
                label: Text(t),
                selected: selected,
                selectedColor: const Color(0xFF58A6FF).withOpacity(0.22),
                labelStyle: TextStyle(
                  color: selected ? const Color(0xFF58A6FF) : Colors.white70,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
                onSelected: _loading
                    ? null
                    : (_) => setState(() => _selectedTopic = t),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _loading ? null : _startSprint,
            icon: const Icon(Icons.flash_on),
            label: const Text('Start 5-Question Sprint'),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionCard() {
    final q = _questions[_currentIndex];
    final options =
        ((q['options'] as List?) ?? []).map((e) => e.toString()).toList();
    final correctIdx = (q['correct_index'] as num?)?.toInt() ?? 0;
    final explanation = (q['explanation'] as String?) ?? '';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF58A6FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Question ${_currentIndex + 1} of ${_questions.length}',
                style: const TextStyle(
                  color: Color(0xFF58A6FF),
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Score: $_score / ${_questions.length}',
                style: const TextStyle(
                  color: Color(0xFF3FB950),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (_currentIndex + 1) / _questions.length,
            backgroundColor: const Color(0xFF0D1117),
            color: const Color(0xFF58A6FF),
          ),
          const SizedBox(height: 16),
          Text(
            '${q['question'] ?? ''}',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          ...List.generate(options.length, (idx) {
            Color borderColor = const Color(0xFF30363D);
            Color fillColor = const Color(0xFF0D1117);

            if (_answeredCurrent) {
              if (idx == correctIdx) {
                borderColor = const Color(0xFF3FB950);
                fillColor = const Color(0xFF3FB950).withOpacity(0.14);
              } else if (idx == _selectedOption) {
                borderColor = Colors.redAccent;
                fillColor = Colors.redAccent.withOpacity(0.14);
              }
            } else if (idx == _selectedOption) {
              borderColor = const Color(0xFF58A6FF);
              fillColor = const Color(0xFF58A6FF).withOpacity(0.14);
            }

            return GestureDetector(
              onTap: _answeredCurrent
                  ? null
                  : () => setState(() => _selectedOption = idx),
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1.3),
                ),
                child: Row(
                  children: [
                    Text(
                      '${String.fromCharCode(65 + idx)}. ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: borderColor == const Color(0xFF30363D)
                            ? Colors.white70
                            : borderColor,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        options[idx],
                        style: const TextStyle(fontSize: 14, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          if (_answeredCurrent && explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1117),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedOption == correctIdx
                        ? 'Correct — Why it works:'
                        : 'Review — Why ${String.fromCharCode(65 + correctIdx)} is right:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      color: _selectedOption == correctIdx
                          ? const Color(0xFF3FB950)
                          : Colors.amberAccent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    explanation,
                    style: const TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (!_answeredCurrent)
            ElevatedButton.icon(
              onPressed: _selectedOption == null ? null : _submitChoice,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Check Answer'),
            )
          else
            ElevatedButton.icon(
              onPressed: _loading ? null : _nextStep,
              icon: Icon(
                _currentIndex + 1 < _questions.length
                    ? Icons.arrow_forward
                    : Icons.emoji_events_outlined,
              ),
              label: Text(
                _currentIndex + 1 < _questions.length
                    ? 'Next Question'
                    : 'Finish Sprint & Log Streak',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF3FB950)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Daily Sprint Complete!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFD29922).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$_updatedStreak-Day Streak',
                  style: const TextStyle(
                    color: Color(0xFFD29922),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Track: $_selectedTopic',
            style: const TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          const SizedBox(height: 6),
          Text(
            'Score: $_score / ${_questions.length}',
            style: const TextStyle(
              color: Color(0xFF3FB950),
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.dashboard_outlined),
                label: const Text('Back to Dashboard'),
              ),
              OutlinedButton.icon(
                onPressed: _startSprint,
                icon: const Icon(Icons.refresh),
                label: const Text('Run Another Sprint'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1117),
        title: const Text('Daily Technical Sprint'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              if (_questions.isEmpty && !_completed) _buildTopicPicker(),
              if (_loading) ...[
                const SizedBox(height: 28),
                const Center(child: CircularProgressIndicator()),
              ],
              if (_questions.isNotEmpty && !_completed) _buildQuestionCard(),
              if (_completed) _buildSummaryCard(),
            ],
          ),
        ),
      ),
    );
  }
}
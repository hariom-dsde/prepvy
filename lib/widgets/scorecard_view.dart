import 'package:flutter/material.dart';
import '../services/interview_api.dart';

class ScorecardView extends StatelessWidget {
  final ScorecardMap scorecard;
  final String? subtitle;

  const ScorecardView({
    super.key,
    required this.scorecard,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final summary = ScorecardMap.from((scorecard['summary'] as Map?) ?? {});
    final rounds = ((scorecard['rounds'] as List?) ?? [])
        .map((e) => ScorecardMap.from(e as Map))
        .toList();
    final awayCount = (scorecard['look_away_count'] as num?)?.toInt() ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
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
                  Expanded(
                    child: Text(
                      '${scorecard['role'] ?? 'Final Interview'} Scorecard',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3FB950).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Overall: ${scorecard['average_score'] ?? '-'} / 10',
                      style: const TextStyle(
                        color: Color(0xFF3FB950),
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                ),
              ],
              const SizedBox(height: 12),
              _ScorecardSection(
                title: 'Hiring Panel Verdict',
                body: '${summary['overall_verdict'] ?? ''}',
              ),
              _ScorecardSection(
                title: 'Top Strengths',
                body: '${summary['top_strengths'] ?? ''}',
              ),
              _ScorecardSection(
                title: 'Key Areas to Improve',
                body: '${summary['key_improvements'] ?? ''}',
              ),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: awayCount >= 4
                      ? Colors.redAccent.withOpacity(0.12)
                      : const Color(0xFF0D1117),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: awayCount >= 4
                        ? Colors.redAccent
                        : const Color(0xFF30363D),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Camera & Presence Report ($awayCount look-away warnings)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: awayCount >= 4
                            ? Colors.redAccent
                            : const Color(0xFF58A6FF),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${summary['eye_contact_feedback'] ?? ''}',
                      style: const TextStyle(fontSize: 13.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Round-by-Round Breakdown',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        ...rounds.map(
          (r) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Round ${r['round']}',
                      style: const TextStyle(
                        color: Color(0xFF58A6FF),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Score: ${r['score']} / 10',
                      style: const TextStyle(
                        color: Color(0xFF3FB950),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Q: ${r['question']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 6),
                _ScorecardSection(
                  title: 'Strengths',
                  body: '${r['strengths']}',
                ),
                _ScorecardSection(
                  title: 'Missing Concepts',
                  body: '${r['missing_concepts']}',
                ),
                _ScorecardSection(
                  title: 'Ideal Answer Tip',
                  body: '${r['ideal_answer_tip']}',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ScorecardSection extends StatelessWidget {
  final String title;
  final String body;

  const _ScorecardSection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 2),
          Text(body, style: const TextStyle(fontSize: 14, height: 1.35)),
        ],
      ),
    );
  }
}
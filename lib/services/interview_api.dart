import 'dart:convert';
import 'dart:typed_data';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;

typedef ScorecardMap = Map<String, dynamic>;

class InterviewApi {
  static const String baseUrl = 'http://127.0.0.1:8000';
  static const String scorecardBoxName = 'prepvy_scorecards';

  static Future<ScorecardMap?> analyzeGaze({
    required String imageBase64,
    double? baselineX,
    double? baselineY,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/analyze-gaze'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'image_base64': imageBase64,
        'baseline_x': baselineX,
        'baseline_y': baselineY,
      }),
    );
    if (response.statusCode != 200) return null;
    return ScorecardMap.from(jsonDecode(response.body) as Map);
  }

  static Future<ScorecardMap> startInterview({
    required String role,
    required String jdText,
    Uint8List? resumeBytes,
    String? resumeFileName,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/ingest-jd'))
      ..fields['role'] = role.trim().isEmpty
          ? 'Data Scientist / AI Engineer'
          : role.trim()
      ..fields['jd_text'] = jdText.trim();

    if (resumeBytes != null && resumeFileName != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'resume_file',
          resumeBytes,
          filename: resumeFileName,
        ),
      );
    }

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200) {
      throw Exception('Backend error (${response.statusCode}): ${response.body}');
    }
    return ScorecardMap.from(jsonDecode(response.body) as Map);
  }

  static Future<ScorecardMap> submitAnswer({
    required String question,
    required String answer,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/submit-answer'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'question': question,
        'answer': answer.trim(),
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Submission error (${response.statusCode}): ${response.body}');
    }
    return ScorecardMap.from(jsonDecode(response.body) as Map);
  }

  static Future<ScorecardMap> fetchFinalScorecard({
    required int lookAwayCount,
    required int totalChecks,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/final-scorecard'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'look_away_count': lookAwayCount,
        'total_checks': totalChecks == 0 ? 1 : totalChecks,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Scorecard error (${response.statusCode}): ${response.body}');
    }
    return ScorecardMap.from(jsonDecode(response.body) as Map);
  }

  static Future<Box> _getScorecardBox() async {
    return Hive.isBoxOpen(scorecardBoxName)
        ? Hive.box(scorecardBoxName)
        : await Hive.openBox(scorecardBoxName);
  }

  static Future<int> saveScorecard(ScorecardMap rawData) async {
    final box = await _getScorecardBox();
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final payload = ScorecardMap.from(jsonDecode(jsonEncode(rawData)) as Map);
    payload['id'] = id;
    payload['created_at'] = DateTime.now().toIso8601String();

    await box.put(id, payload);
    await box.flush();
    return box.length;
  }

  static List<ScorecardMap> getSavedScorecards() {
    if (!Hive.isBoxOpen(scorecardBoxName)) return [];
    final box = Hive.box(scorecardBoxName);
    final list = box.values.map((e) => ScorecardMap.from(e as Map)).toList();
    list.sort((a, b) {
      final aDate = (a['created_at'] as String?) ?? '';
      final bDate = (b['created_at'] as String?) ?? '';
      return bDate.compareTo(aDate);
    });
    return list;
  }

  static Future<void> deleteScorecard(String id) async {
    final box = await _getScorecardBox();
    await box.delete(id);
    await box.flush();
  }
}
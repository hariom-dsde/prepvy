import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../services/interview_api.dart';
import '../widgets/camera_monitor.dart';
import '../widgets/scorecard_view.dart';

class MockInterviewScreen extends StatefulWidget {
  const MockInterviewScreen({super.key});

  @override
  State<MockInterviewScreen> createState() => _MockInterviewScreenState();
}

class _MockInterviewScreenState extends State<MockInterviewScreen> {
  final _cameraKey = GlobalKey<CameraMonitorState>();
  final _roleCtrl = TextEditingController(text: 'Data Scientist / AI Engineer');
  final _jdCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();

  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();

  // Camera status synced from CameraMonitor
  bool _canStartCamera = false;
  String _cameraStatusReason = 'Checking lighting & face...';
  int _lookAwayCount = 0;

  // Resume & Interview State
  Uint8List? _resumeBytes;
  String? _resumeFileName;
  int _indexedChunks = 0;

  bool _loading = false;
  bool _wantListening = false;
  bool _isListening = false;
  bool _speechAvailable = false;
  String _committedSpeech = '';

  int _roundNumber = 0;
  int _answeredRounds = 0;
  String? _currentQuestion;
  ScorecardMap? _finalScorecard;

  @override
  void initState() {
    super.initState();
    _initAudio();
  }

  Future<void> _initAudio() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.95);
    await _tts.setPitch(1.0);
    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          if (_wantListening) {
            _committedSpeech = _answerCtrl.text.trim();
            Future.delayed(const Duration(milliseconds: 250), () {
              if (_wantListening && mounted) {
                _startListeningChunk();
              }
            });
          } else {
            setState(() => _isListening = false);
          }
        }
      },
      onError: (_) {
        if (!mounted) return;
        if (_wantListening) {
          Future.delayed(const Duration(milliseconds: 400), () {
            if (_wantListening && mounted) {
              _startListeningChunk();
            }
          });
        } else {
          setState(() => _isListening = false);
        }
      },
    );
    if (mounted) {
      setState(() => _speechAvailable = available);
    }
  }

  Future<void> _speakQuestion(String text) async {
    await _tts.stop();
    await _tts.speak(text);
  }

  Future<void> _startListeningChunk() async {
    if (!_speechAvailable || !_wantListening) return;
    setState(() => _isListening = true);
    await _speech.listen(
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 30),
      onResult: (result) {
        final spoken = result.recognizedWords.trim();
        if (spoken.isEmpty) return;

        final combined =
            _committedSpeech.isEmpty ? spoken : '$_committedSpeech$spoken';

        setState(() {
          _answerCtrl.text = combined;
          _answerCtrl.selection = TextSelection.fromPosition(
            TextPosition(offset: _answerCtrl.text.length),
          );
        });

        if (result.finalResult) {
          _committedSpeech = combined;
        }
      },
    );
  }

  Future<void> _toggleListening() async {
    if (!_speechAvailable) {
      _showSnack('Microphone unavailable in Chrome. Allow mic permission first.');
      return;
    }

    if (_wantListening) {
      _wantListening = false;
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }

    await _tts.stop();
    _committedSpeech = _answerCtrl.text.trim();
    _wantListening = true;
    await _startListeningChunk();
  }

  Future<void> _stopListeningCleanly() async {
    _wantListening = false;
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
    }
  }

  Future<void> _pickResumePdf() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (file != null) {
      final bytes = await file.readAsBytes();
      setState(() {
        _resumeBytes = bytes;
        _resumeFileName = file.name;
      });
    }
  }

  Future<void> _startSession() async {
    if (!_canStartCamera) {
      _showSnack('Ensure good lighting and keep your head straight first.');
      return;
    }

    await _tts.stop();
    await _stopListeningCleanly();
    _cameraKey.currentState?.resetSessionMetrics();

    setState(() {
      _loading = true;
      _finalScorecard = null;
      _answeredRounds = 0;
      _lookAwayCount = 0;
    });

    try {
      final data = await InterviewApi.startInterview(
        role: _roleCtrl.text,
        jdText: _jdCtrl.text,
        resumeBytes: _resumeBytes,
        resumeFileName: _resumeFileName,
      );

      final question = data['question'] as String?;
      setState(() {
        _currentQuestion = question;
        _roundNumber = (data['round_number'] as num?)?.toInt() ?? 1;
        _indexedChunks = (data['chunks'] as num?)?.toInt() ?? 0;
        _answerCtrl.clear();
        _committedSpeech = '';
      });

      if (question != null && question.isNotEmpty) {
        await _speakQuestion(question);
      }
    } catch (e) {
      _showSnack('Could not reach backend at ${InterviewApi.baseUrl}:$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitAndContinue() async {
    if (_currentQuestion == null || _answerCtrl.text.trim().isEmpty) return;

    await _tts.stop();
    await _stopListeningCleanly();

    setState(() => _loading = true);

    try {
      final data = await InterviewApi.submitAnswer(
        question: _currentQuestion!,
        answer: _answerCtrl.text,
      );

      final nextQ = data['next_question'] as String?;
      setState(() {
        _answeredRounds++;
        _roundNumber =
            (data['round_number'] as num?)?.toInt() ?? (_roundNumber + 1);
        _currentQuestion = nextQ;
        _answerCtrl.clear();
        _committedSpeech = '';
      });

      if (nextQ != null && nextQ.isNotEmpty) {
        await _speakQuestion(nextQ);
      }
    } catch (e) {
      _showSnack('Failed to submit answer: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _finishInterview() async {
    await _tts.stop();
    await _stopListeningCleanly();

    if (_currentQuestion != null && _answerCtrl.text.trim().isNotEmpty) {
      setState(() => _loading = true);
      try {
        await InterviewApi.submitAnswer(
          question: _currentQuestion!,
          answer: _answerCtrl.text,
        );
        _answeredRounds++;
        _answerCtrl.clear();
        _committedSpeech = '';
      } catch (_) {}
    }

    if (_answeredRounds == 0) {
      _showSnack('Answer at least one question before finishing.');
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() => _loading = true);

    try {
      final camState = _cameraKey.currentState;
      final data = await InterviewApi.fetchFinalScorecard(
        lookAwayCount: camState?.lookAwayCount ?? _lookAwayCount,
        totalChecks: camState?.totalChecks ?? 1,
      );

      final totalSaved = await InterviewApi.saveScorecard(data);
      camState?.stopWebcam();

      _showSnack('Scorecard saved to dashboard! (Total saved: $totalSaved)');
      setState(() {
        _finalScorecard = data;
        _currentQuestion = null;
      });
    } catch (e) {
      _showSnack('Failed to generate scorecard: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _tts.stop();
    _speech.stop();
    _roleCtrl.dispose();
    _jdCtrl.dispose();
    _answerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1117),
        title: const Text('AI Voice Mock Interviewer'),
      ),
      body: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      right: _finalScorecard == null ? 190 : 0,
                    ),
                    child: Container(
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
                            '1. Camera Check, Resume & Role Setup',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _roleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Target Role',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _loading ? null : _pickResumePdf,
                                icon: const Icon(Icons.upload_file),
                                label: Text(
                                  _resumeFileName ?? 'Upload Resume (PDF)',
                                ),
                              ),
                              if (_indexedChunks > 0)
                                Text(
                                  '$_indexedChunks RAG chunks indexed',
                                  style: const TextStyle(
                                    color: Color(0xFF3FB950),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _jdCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Paste Job Description (optional)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: (_loading || !_canStartCamera)
                                ? null
                                : _startSession,
                            icon: const Icon(Icons.record_voice_over),
                            label: Text(_currentQuestion == null
                                ? 'Start Voice Interview'
                                : 'Restart Interview'),
                          ),
                          if (!_canStartCamera && _finalScorecard == null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Camera Check: $_cameraStatusReason (unlocks when face is straight in good light)',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_loading) ...[
                    const SizedBox(height: 24),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  if (_currentQuestion != null && _finalScorecard == null) ...[
                    const SizedBox(height: 16),
                    if (_lookAwayCount >= 3)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Attention Alert: $_lookAwayCount warnings logged. Keep your head straight and centered.',
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(16),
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
                                'Round $_roundNumber Question',
                                style: const TextStyle(
                                  color: Color(0xFF58A6FF),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Speak Question Again',
                                onPressed: () =>
                                    _speakQuestion(_currentQuestion!),
                                icon: const Icon(
                                  Icons.volume_up,
                                  color: Color(0xFF58A6FF),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _currentQuestion!,
                            style: const TextStyle(fontSize: 15, height: 1.45),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _answerCtrl,
                            maxLines: 4,
                            onChanged: (val) {
                              if (!_isListening) {
                                _committedSpeech = val.trim();
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Your Spoken / Typed Answer',
                              hintText:
                                  'Tap "Tap to Speak" below or type your answer...',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isListening
                                      ? Colors.redAccent
                                      : const Color(0xFF21262D),
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: _loading ? null : _toggleListening,
                                icon: Icon(_isListening ? Icons.stop : Icons.mic),
                                label: Text(
                                  _isListening
                                      ? 'Stop Listening'
                                      : 'Tap to Speak',
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed:
                                    _loading ? null : _submitAndContinue,
                                icon: const Icon(Icons.arrow_forward),
                                label: const Text('Submit & Next Question'),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF3FB950),
                                  side: const BorderSide(
                                    color: Color(0xFF3FB950),
                                  ),
                                ),
                                onPressed: _loading ? null : _finishInterview,
                                icon: const Icon(Icons.assessment_outlined),
                                label: const Text('Finish & View Scorecard'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_finalScorecard != null) ...[
                    const SizedBox(height: 16),
                    ScorecardView(scorecard: _finalScorecard!),
                  ],
                ],
              ),
            ),
          ),
          if (_finalScorecard == null)
            Positioned(
              top: 12,
              right: 12,
              child: CameraMonitor(
                key: _cameraKey,
                isInterviewActive: _currentQuestion != null,
                onStatusChanged: (canStart, reason, awayCount) {
                  setState(() {
                    _canStartCamera = canStart;
                    _cameraStatusReason = reason;
                    _lookAwayCount = awayCount;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }
}
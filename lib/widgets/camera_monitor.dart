import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import '../services/interview_api.dart';

class CameraMonitor extends StatefulWidget {
  final bool isInterviewActive;
  final void Function(bool canStart, String statusReason, int lookAwayCount)
      onStatusChanged;

  const CameraMonitor({
    super.key,
    required this.isInterviewActive,
    required this.onStatusChanged,
  });

  @override
  State<CameraMonitor> createState() => CameraMonitorState();
}

class CameraMonitorState extends State<CameraMonitor> {
  late final String _cameraViewType;
  html.VideoElement? _videoElement;
  html.CanvasElement? _captureCanvas;
  html.MediaStream? _mediaStream;
  Timer? _gazeTimer;

  bool _cameraReady = false;
  bool _isAnalyzingFrame = false;
  String _cameraError = '';

  String _cameraStatus = 'no_face';
  bool _faceVisible = false;
  String _gazeStatusReason = 'Checking lighting & face...';
  bool _isLookingAway = false;
  int _consecutiveAwayFrames = 0;
  int _lookAwayCount = 0;
  int _totalGazeChecks = 0;
  double? _baselineX;
  double? _baselineY;

  int get lookAwayCount => _lookAwayCount;
  int get totalChecks => _totalGazeChecks == 0 ? 1 : _totalGazeChecks;

  @override
  void initState() {
    super.initState();
    _cameraViewType = 'prepvy-webcam-${DateTime.now().millisecondsSinceEpoch}';
    _initWebcam();
  }

  void resetSessionMetrics() {
    setState(() {
      _consecutiveAwayFrames = 0;
      _isLookingAway = false;
      _lookAwayCount = 0;
      _totalGazeChecks = 0;
    });
    _notifyParent();
  }

  void stopWebcam() {
    _gazeTimer?.cancel();
    _mediaStream?.getTracks().forEach((track) => track.stop());
    _mediaStream = null;
  }

  void _notifyParent() {
    final bool canStart =
        _cameraReady && _faceVisible && _cameraStatus == 'good';
    widget.onStatusChanged(canStart, _gazeStatusReason, _lookAwayCount);
  }

  Future<void> _initWebcam() async {
    try {
      final video = html.VideoElement()
        ..autoplay = true
        ..muted = true
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.transform = 'scaleX(-1)';
      video.setAttribute('playsinline', 'true');

      ui_web.platformViewRegistry.registerViewFactory(
        _cameraViewType,
        (int viewId) => video,
      );

      final stream = await html.window.navigator.mediaDevices?.getUserMedia({
        'video': {'facingMode': 'user', 'width': 320, 'height': 240},
        'audio': false,
      });

      if (stream == null) {
        if (mounted) {
          setState(() => _cameraError = 'Camera unavailable');
          _notifyParent();
        }
        return;
      }

      video.srcObject = stream;
      await video.play();

      _videoElement = video;
      _mediaStream = stream;
      _captureCanvas = html.CanvasElement(width: 320, height: 240);

      if (mounted) {
        setState(() => _cameraReady = true);
        _notifyParent();
      }

      _gazeTimer = Timer.periodic(const Duration(milliseconds: 750), (_) {
        _sendFrameToBackend();
      });
    } catch (_) {
      if (mounted) {
        setState(() => _cameraError = 'Allow camera permission');
        _notifyParent();
      }
    }
  }

  Future<void> _sendFrameToBackend() async {
    if (!_cameraReady ||
        _isAnalyzingFrame ||
        _videoElement == null ||
        _captureCanvas == null ||
        _videoElement!.readyState < 2) {
      return;
    }

    _isAnalyzingFrame = true;
    try {
      final ctx = _captureCanvas!.context2D;
      ctx.drawImageScaled(_videoElement!, 0, 0, 320, 240);
      final dataUrl = _captureCanvas!.toDataUrl('image/jpeg', 0.75);

      final data = await InterviewApi.analyzeGaze(
        imageBase64: dataUrl,
        baselineX: _baselineX,
        baselineY: _baselineY,
      );

      if (data == null || !mounted) return;

      final String status = (data['status'] as String?) ?? 'no_face';
      final bool visible = data['face_visible'] == true;
      final String reason = (data['reason'] as String?) ?? 'Checking...';
      final double? cx = (data['center_x'] as num?)?.toDouble();
      final double? cy = (data['center_y'] as num?)?.toDouble();

      if (status == 'good' && visible && cx != null && cy != null) {
        _baselineX ??= cx;
        _baselineY ??= cy;
      }

      final bool awayNow = data['looking_away'] == true ||
          (widget.isInterviewActive &&
              (status == 'no_face' || status == 'low_light'));

      if (widget.isInterviewActive) {
        _totalGazeChecks++;
      }

      if (awayNow) {
        _consecutiveAwayFrames++;
        if (_consecutiveAwayFrames >= 2) {
          setState(() {
            _cameraStatus = status;
            _faceVisible = visible;
            _isLookingAway = true;
            _gazeStatusReason = reason;
            if (widget.isInterviewActive &&
                (_consecutiveAwayFrames == 2 ||
                    _consecutiveAwayFrames % 4 == 0)) {
              _lookAwayCount++;
            }
          });
          _notifyParent();
        }
      } else {
        _consecutiveAwayFrames = 0;
        setState(() {
          _cameraStatus = status;
          _faceVisible = visible;
          _isLookingAway = false;
          _gazeStatusReason = reason;
        });
        _notifyParent();
      }
    } catch (_) {
      // Ignore transient polling hiccups
    } finally {
      _isAnalyzingFrame = false;
    }
  }

  @override
  void dispose() {
    stopWebcam();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    String statusText;

    if (!_cameraReady) {
      statusColor = Colors.white54;
      statusText = _cameraError.isEmpty ? 'Starting camera...' : _cameraError;
    } else if (_cameraStatus == 'low_light') {
      statusColor = Colors.amberAccent;
      statusText = _gazeStatusReason;
    } else if (_isLookingAway) {
      statusColor = Colors.redAccent;
      statusText = widget.isInterviewActive
          ? 'Warning: $_gazeStatusReason ($_lookAwayCount)'
          : 'Warning: $_gazeStatusReason';
    } else if (!_faceVisible || _cameraStatus == 'no_face') {
      statusColor = Colors.amberAccent;
      statusText = _gazeStatusReason;
    } else {
      statusColor = const Color(0xFF3FB950);
      statusText = 'Face position: Good';
    }

    final borderColor = _isLookingAway
        ? Colors.redAccent
        : (_cameraStatus == 'good' && _faceVisible
            ? const Color(0xFF3FB950)
            : Colors.amberAccent);

    return Container(
      width: 178,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _cameraReady ? borderColor : const Color(0xFF30363D),
          width: _isLookingAway ? 1.8 : 1.2,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 164,
              height: 116,
              child: _cameraReady
                  ? HtmlElementView(viewType: _cameraViewType)
                  : Container(
                      color: const Color(0xFF0D1117),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.videocam_outlined,
                        color: Colors.white38,
                        size: 28,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            statusText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }
}
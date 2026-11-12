import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

import '../transcribe_service.dart';
import '../api.dart';
import '../state.dart';

class VoiceTransactionUI extends StatefulWidget {
  const VoiceTransactionUI({super.key});

  @override
  State<VoiceTransactionUI> createState() => _VoiceTransactionUIState();
}

class _VoiceTransactionUIState extends State<VoiceTransactionUI> {
  bool _isRecording = false;
  bool _isProcessing = false;
  bool _showFallbackInput = false;

  late final AudioRecorder _audioRecorder;
  String? _audioFilePath;
  final TextEditingController _fallbackController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
  }

  @override
  void dispose() {
    _audioRecorder.dispose();
    _fallbackController.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    try {
      PermissionStatus status = await Permission.microphone.request();
      if (status != PermissionStatus.granted) {
        _showSnackBar('Cần cấp quyền micro.', Colors.red);
        return;
      }

      if (!await _audioRecorder.hasPermission()) return;

      final Directory tempDir = await getTemporaryDirectory();
      _audioFilePath =
          '${tempDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: _audioFilePath!,
      );

      setState(() {
        _isRecording = true;
        _showFallbackInput = false;
      });
    } catch (e) {
      _showSnackBar('Lỗi khởi động micro', Colors.red);
    }
  }

  Future<void> _stopAndProcessRecording() async {
    if (!_isRecording) return;

    try {
      final path = await _audioRecorder.stop();

      if (!mounted) return;

      setState(() {
        _isRecording = false;
        _isProcessing = true;
      });

      if (path != null) {
        String rawTranscript = await transcribeAudio(path);

        if (!mounted) return;

        _processTransactionData(rawTranscript);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isProcessing = false;
        _showFallbackInput = true;
      });
      _showSnackBar('Không thể nhận diện. Vui lòng nhập tay!', Colors.orange);
    }
  }

  Future<void> _processTransactionData(String textInput) async {
    final state = AppScope.of(context);
    await state.addItems([Item('voice', textInput.trim())]);
    if (!mounted) return;
    setState(() {
      _isProcessing = false;
    });
    if (state.error != null) {
      _showSnackBar(state.error!, Colors.red);
      return;
    }
    _showSnackBar('Voice transaction added.', Colors.green);
  }

  void _showSnackBar(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    if (_showFallbackInput) {
      return Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _fallbackController,
              decoration: const InputDecoration(
                labelText: 'Nhập nội dung giao dịch...',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.keyboard),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (_fallbackController.text.isNotEmpty) {
                  _processTransactionData(_fallbackController.text);
                  _fallbackController.clear();
                  setState(() => _showFallbackInput = false);
                }
              },
              child: const Text('Xác nhận giao dịch'),
            ),
          ],
        ),
      );
    }

    if (_isProcessing) {
      return const Padding(
        padding: EdgeInsets.all(20.0),
        child: CircularProgressIndicator(),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedOpacity(
          opacity: _isRecording ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: const Padding(
            padding: EdgeInsets.only(bottom: 16.0),
            child: Text(
              'Đang lắng nghe...',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        GestureDetector(
          onLongPress: _startRecording,
          onLongPressUp: _stopAndProcessRecording,
          onLongPressEnd: (details) => _stopAndProcessRecording(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            width: _isRecording ? 90.0 : 70.0,
            height: _isRecording ? 90.0 : 70.0,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isRecording ? Colors.redAccent : Colors.blue,
              boxShadow: _isRecording
                  ? [
                      BoxShadow(
                        color: Colors.redAccent.withValues(alpha: 0.6),
                        blurRadius: 20.0,
                        spreadRadius: 5.0,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.4),
                        blurRadius: 10.0,
                        spreadRadius: 2.0,
                      ),
                    ],
            ),
            child: Icon(
              _isRecording ? Icons.mic : Icons.mic_none,
              color: Colors.white,
              size: _isRecording ? 40.0 : 32.0,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Nhấn giữ để nói', style: TextStyle(color: Colors.grey)),
      ],
    );
  }
}

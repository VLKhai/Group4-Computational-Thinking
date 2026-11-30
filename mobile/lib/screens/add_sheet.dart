import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart' as common show Banner;

enum AddTab { auto, receipt, voice, manual, bank, platformText }

Future<void> showAddSheet(BuildContext context, {AddTab tab = AddTab.manual}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _AddSheet(initial: tab),
  );
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.initial});

  final AddTab initial;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  late AddTab _tab = widget.initial;

  Future<void> _add(List<Item> items) async {
    final state = AppScope.of(context);
    Navigator.of(context).pop();
    await state.addItems(items);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Add records',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              for (final (tab, label) in const [
                (AddTab.auto, 'Auto'),
                (AddTab.receipt, 'Scan'),
                (AddTab.voice, 'Voice'),
                (AddTab.manual, 'Type'),
                (AddTab.bank, 'SMS'),
                (AddTab.platformText, 'App text'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _tab == tab,
                  onSelected: (_) => setState(() => _tab = tab),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: switch (_tab) {
              AddTab.auto => _LinesTab(
                key: const ValueKey('auto'),
                channel: 'auto',
                hint: 'Paste anything, one per line. We work out how to read each one.',
                placeholder: 'hom nay an trua can tin 35 nghin',
                onAdd: _add,
              ),
              AddTab.receipt => _ReceiptTab(onAdd: _add),
              AddTab.voice => _VoiceTab(onAdd: _add),
              AddTab.manual => _LinesTab(
                key: const ValueKey('manual'),
                channel: 'manual',
                hint: 'One per line: date | amount | note. Start the note with + for income.',
                placeholder: '12/10 | 35k | an trua can tin',
                onAdd: _add,
              ),
              AddTab.bank => _LinesTab(
                key: const ValueKey('bank'),
                channel: 'bank',
                hint: 'Paste bank SMS or app notifications, one per line.',
                placeholder: 'VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE',
                onAdd: _add,
              ),
              AddTab.platformText => _LinesTab(
                key: const ValueKey('platform_text'),
                channel: 'platform_text',
                hint: 'Paste GrabFood, MoMo, Shopee or CGV text.',
                placeholder: 'GrabFood\nOrder date: 14/11/2026\nTotal payment: 185,000 VND',
                splitLines: false,
                onAdd: _add,
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _LinesTab extends StatefulWidget {
  const _LinesTab({
    super.key,
    required this.channel,
    required this.hint,
    required this.placeholder,
    this.splitLines = true,
    required this.onAdd,
  });

  final String channel;
  final String hint;
  final String placeholder;
  final bool splitLines;
  final Future<void> Function(List<Item>) onAdd;

  @override
  State<_LinesTab> createState() => _LinesTabState();
}

class _LinesTabState extends State<_LinesTab> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.hint, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 10),
        TextField(
          controller: _text,
          minLines: 3,
          maxLines: 6,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: widget.placeholder),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _text.text.trim().isEmpty
              ? null
              : () => widget.onAdd(
                  widget.splitLines
                      ? [
                          for (final line in _text.text.split('\n'))
                            if (line.trim().isNotEmpty)
                              Item(widget.channel, line.trim()),
                        ]
                      : [Item(widget.channel, _text.text.trim())],
                ),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _VoiceTab extends StatefulWidget {
  const _VoiceTab({required this.onAdd});

  final Future<void> Function(List<Item>) onAdd;

  @override
  State<_VoiceTab> createState() => _VoiceTabState();
}

class _VoiceTabState extends State<_VoiceTab> {
  final _recorder = AudioRecorder();
  final _text = TextEditingController();
  bool _recording = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _recorder.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _transcribe(Uint8List bytes, String name) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final transcript = await AppScope.of(context).api.transcribe(bytes, name);
      _text.text = transcript;
      if (transcript.isEmpty) {
        _error = "Didn't catch anything. Try again closer to the mic, or type the note.";
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      setState(() => _recording = false);
      if (path != null) {
        await _transcribe(await XFile(path).readAsBytes(), 'recording.wav');
      }
      return;
    }
    // Phone browsers only offer the microphone on HTTPS pages (scripts/serve_phone.py).
    const micHint = kIsWeb
        ? 'Allow microphone access. On a phone, open the app over https://.'
        : 'Allow microphone access to record a note.';
    try {
      if (!await _recorder.hasPermission()) {
        setState(() => _error = micHint);
        return;
      }
      final path = kIsWeb
          ? ''
          : '${(await getTemporaryDirectory()).path}/note.wav';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
    } catch (_) {
      setState(() => _error = micHint);
      return;
    }
    setState(() {
      _recording = true;
      _error = null;
    });
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    if (picked.isEmpty) return;
    await _transcribe(await picked.first.readAsBytes(), picked.first.name);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: EdgeInsets.all(_recording ? 12 : 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (_recording ? critical : scheme.primary).withValues(
                alpha: 0.15,
              ),
            ),
            child: IconButton.filled(
              iconSize: 34,
              style: IconButton.styleFrom(
                backgroundColor: _recording ? critical : scheme.primary,
                minimumSize: const Size(76, 76),
              ),
              tooltip: _recording ? 'Stop recording' : 'Record',
              onPressed: _busy ? null : _toggleRecording,
              icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: _busy || _recording ? null : _pickFile,
            child: const Text('Or upload an audio file'),
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) ...[
          common.Banner(
            message: _error!,
            color: warning,
            icon: Icons.construction_rounded,
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        TextField(
          controller: _text,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'What you said',
            hintText: 'hom nay an trua can tin 35 nghin',
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _text.text.trim().isEmpty
              ? null
              // Stamped with today, so 'hom qua' still means yesterday when re-analysed later.
              : () => widget.onAdd([
                  Item(
                    'voice',
                    '@${isoDate(DateTime.now())} ${_text.text.trim()}',
                  ),
                ]),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _ReceiptTab extends StatefulWidget {
  const _ReceiptTab({required this.onAdd});

  final Future<void> Function(List<Item>) onAdd;

  @override
  State<_ReceiptTab> createState() => _ReceiptTabState();
}

class _ReceiptTabState extends State<_ReceiptTab> {
  final _merchant = TextEditingController();
  final _amount = TextEditingController();
  String? _date;
  Uint8List? _image;
  bool _busy = false;
  bool _readDone = false;
  String? _error;

  @override
  void dispose() {
    _merchant.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 2000);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _image = bytes;
      _busy = true;
      _readDone = false;
      _error = null;
    });
    if (!mounted) return;
    try {
      final draft = await AppScope.of(context).api
          .readReceipt(bytes, file.mimeType ?? 'image/jpeg');
      _merchant.text = draft.description;
      _amount.text = draft.amount?.abs().toString() ?? '';
      _date = draft.date;
      _readDone = true;
      if (draft.amount == null) {
        _error =
            "The amount couldn't be read. Enter it below or retake the photo.";
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 2);
    final lastDate = DateTime(now.year + 1);
    final selectedDate = _date == null ? now : DateTime.parse(_date!);
    final initialDate = selectedDate.isBefore(firstDate)
        ? firstDate
        : selectedDate.isAfter(lastDate)
        ? lastDate
        : selectedDate;
    final picked = await showDatePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDate: initialDate,
    );
    if (picked != null) setState(() => _date = isoDate(picked));
  }

  void _confirm() {
    final date = DateTime.parse(_date!);
    final merchant = _merchant.text.replaceAll('|', ' ').trim();
    widget.onAdd([
      Item(
        'receipt',
        '${date.day}/${date.month}/${date.year} | ${_amount.text.trim()} | $merchant',
      ),
    ]);
  }

  bool get _complete =>
      _date != null &&
      int.tryParse(_amount.text.trim()) != null &&
      _merchant.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: 150,
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            child: _image == null
                ? Center(
                    child: Icon(
                      Icons.receipt_long_rounded,
                      size: 46,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : Image.memory(_image!, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (!kIsWeb) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_rounded),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          common.Banner(
            message: _error!,
            color: warning,
            icon: Icons.construction_rounded,
          ),
        ],
        if (_readDone) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _merchant,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Merchant'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Amount (VND)'),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event_rounded),
            label: Text(_date == null ? 'Choose a date' : longDate(_date!)),
          ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _complete ? _confirm : null,
            child: const Text('Confirm and add'),
          ),
        ],
      ],
    );
  }
}

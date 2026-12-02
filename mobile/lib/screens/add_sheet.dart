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
import '../widgets/answer_dialog.dart';
import '../widgets/common.dart' as common show Banner;

/// `text` reads typed entries, pasted bank SMS and anything else, one per line.
enum AddTab { text, receipt, voice, platformText }

/// Opens the add sheet. Whatever the user confirms is added, and any question about the
/// new transactions (e.g. is this money income or a repayment?) is asked straight away.
Future<void> showAddSheet(BuildContext context, {AddTab tab = AddTab.text}) async {
  final state = AppScope.of(context);
  final added = await showModalBottomSheet<List<Item>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _AddSheet(initial: tab),
  );
  if (added == null || added.isEmpty) return;
  final followUps = await state.addItems(added);
  for (final question in followUps) {
    if (!context.mounted) return;
    if (!await answerQuestion(context, state, question)) return;
  }
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.initial});

  final AddTab initial;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  late AddTab _tab = widget.initial;

  /// Items waiting for the user to confirm how they were read.
  List<Item>? _pending;

  void _review(List<Item> items) => setState(() => _pending = items);

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: pending != null
            ? _ConfirmStep(
                key: ValueKey(pending),
                items: pending,
                onBack: () => setState(() => _pending = null),
              )
            : Column(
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
                        (AddTab.text, 'Type or paste'),
                        (AddTab.receipt, 'Scan'),
                        (AddTab.voice, 'Voice'),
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
                  switch (_tab) {
                    AddTab.text => _LinesTab(
                      key: const ValueKey('text'),
                      channel: 'auto',
                      hint:
                          'One per line: date, amount, note (date optional, '
                          '+ for income), or paste a bank SMS. Each line is read '
                          'on its own and shown to you before it is added.',
                      placeholder:
                          '12/10, 35k, an trua can tin\n'
                          'vcb: tk 0123 -45,000vnd 05/10 highlands',
                      onAdd: _review,
                    ),
                    AddTab.receipt => _ReceiptTab(onRead: _review),
                    AddTab.voice => _VoiceTab(onAdd: _review),
                    AddTab.platformText => _LinesTab(
                      key: const ValueKey('platform_text'),
                      channel: 'platform_text',
                      hint: 'Paste GrabFood, MoMo, Shopee or CGV text.',
                      placeholder:
                          'GrabFood\nOrder date: 14/11/2026\nTotal payment: 185,000 VND',
                      splitLines: false,
                      onAdd: _review,
                    ),
                  },
                ],
              ),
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
  final void Function(List<Item>) onAdd;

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
          child: const Text('Check'),
        ),
      ],
    );
  }
}

/// Shows how each new item was read and lets the user fix it before it is added: the
/// amount, income or expense, the note, and the date and category when they are missing.
class _ConfirmStep extends StatefulWidget {
  const _ConfirmStep({super.key, required this.items, required this.onBack});

  final List<Item> items;
  final VoidCallback onBack;

  @override
  State<_ConfirmStep> createState() => _ConfirmStepState();
}

class _ConfirmStepState extends State<_ConfirmStep> {
  List<_Draft>? _drafts;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final d in _drafts ?? const <_Draft>[]) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final state = AppScope.of(context);
    try {
      final read = await state.api.preview(
        widget.items,
        state.today,
        settings: state.accountSettings,
      );
      if (!mounted) return;
      setState(() {
        _drafts = [
          for (var i = 0; i < widget.items.length; i++)
            _Draft(widget.items[i], read[i]),
        ];
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  List<_Draft> get _kept => [
    for (final d in _drafts ?? const <_Draft>[])
      if (!d.removed) d,
  ];

  Future<void> _confirm() async {
    final state = AppScope.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final d in _kept) {
        if (d.preview.needsCategory && d.category != null) {
          await state.api.rememberCategory(
            d.note.text.trim(),
            d.category!,
            settings: state.accountSettings,
          );
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop([for (final d in _kept) d.toItem()]);
  }

  @override
  Widget build(BuildContext context) {
    final drafts = _drafts;
    final kept = _kept;
    final ready = kept.isNotEmpty && kept.every((d) => d.complete);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: _saving ? null : widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 4),
            const Expanded(
              child: Text(
                'Is this right?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const Text(
          'Check each entry before it joins your month.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[
          common.Banner(
            message: _error!,
            color: critical,
            icon: Icons.cloud_off_rounded,
          ),
          const SizedBox(height: 10),
        ],
        if (drafts == null && _error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
        for (final d in kept) ...[
          _DraftCard(draft: d, onChanged: () => setState(() {})),
          const SizedBox(height: 10),
        ],
        if (drafts != null && kept.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Nothing left to add.', textAlign: TextAlign.center),
          ),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: ready && !_saving ? _confirm : null,
          icon: const Icon(Icons.check_rounded),
          label: Text(
            kept.length > 1 ? 'Confirm and add ${kept.length}' : 'Confirm and add',
          ),
        ),
        if (drafts != null && !ready && kept.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Fill in what is marked before adding.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}

class _Draft {
  _Draft(this.item, this.preview)
    : note = TextEditingController(text: preview.description),
      amount = TextEditingController(text: preview.amount?.toString() ?? ''),
      date = preview.date,
      type = preview.type == 'Income' ? 'Income' : 'Expense',
      category = preview.needsCategory ? null : preview.category;

  final Item item;
  final PreviewItem preview;
  final TextEditingController note;
  final TextEditingController amount;
  String? date;
  String type;
  String? category;
  bool removed = false;

  bool get isTransfer => preview.type == 'Transfer';
  int? get amountValue => int.tryParse(amount.text.replaceAll(RegExp(r'[,.\s]'), ''));

  bool get complete =>
      (amountValue ?? 0) > 0 &&
      date != null &&
      note.text.trim().isNotEmpty &&
      (!preview.needsCategory || category != null);

  bool get _edited =>
      !preview.readable ||
      preview.needsDate ||
      date != preview.date ||
      amountValue != preview.amount ||
      note.text.trim() != preview.description.trim() ||
      (!isTransfer && type != preview.type);

  /// The original item when nothing changed; otherwise a typed entry with the fixed values.
  Item toItem() {
    if (!_edited) return item;
    final d = DateTime.parse(date!);
    final sign = type == 'Income' && !isTransfer ? '+' : '';
    final channel = item.channel == 'receipt' ? 'receipt' : 'manual';
    return Item(
      channel,
      '${d.day}/${d.month}/${d.year}, $sign$amountValue, ${note.text.trim()}',
    );
  }

  void dispose() {
    note.dispose();
    amount.dispose();
  }
}

const _readerLabels = {
  'bank': 'Bank SMS',
  'manual': 'Typed entry',
  'voice': 'Voice note',
  'receipt': 'Receipt',
  'platform_text': 'App text',
  'screenshot': 'Screenshot',
};

class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.draft, required this.onChanged});

  final _Draft draft;
  final VoidCallback onChanged;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    // Start on the month being analysed (it differs from today for the sample month).
    final current = DateTime.parse(draft.date ?? AppScope.of(context).today);
    final first = DateTime(now.year - 2);
    final last = DateTime(now.year + 1);
    final picked = await showDatePicker(
      context: context,
      helpText: 'When did this happen?',
      firstDate: first,
      lastDate: last,
      initialDate: current.isBefore(first) || current.isAfter(last) ? now : current,
    );
    if (picked != null) {
      draft.date = isoDate(picked);
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = draft.preview;
    final scheme = Theme.of(context).colorScheme;
    final missingDate = draft.date == null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  p.readable ? Icons.check_circle_outline_rounded : Icons.help_outline_rounded,
                  size: 18,
                  color: p.readable ? good : warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    p.readable
                        ? 'Read as ${_readerLabels[p.used] ?? 'an entry'}'
                        : "Couldn't read: ${draft.item.content}",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    draft.removed = true;
                    onChanged();
                  },
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (draft.isTransfer)
                    const Text(
                      'Transfer between your own accounts: not counted as income or expense.',
                      style: TextStyle(fontSize: 12.5),
                    )
                  else
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Expense', label: Text('Expense')),
                        ButtonSegment(value: 'Income', label: Text('Income')),
                      ],
                      selected: {draft.type},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) {
                        draft.type = s.first;
                        onChanged();
                      },
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: draft.note,
                          onChanged: (_) => onChanged(),
                          decoration: const InputDecoration(
                            labelText: 'What for',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: draft.amount,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => onChanged(),
                          decoration: const InputDecoration(
                            labelText: 'Amount (VND)',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _pickDate(context),
                      style: missingDate
                          ? TextButton.styleFrom(foregroundColor: warning)
                          : null,
                      icon: Icon(
                        missingDate ? Icons.event_busy_rounded : Icons.event_rounded,
                      ),
                      label: Text(
                        missingDate
                            ? 'When was this? Choose a date'
                            : longDate(draft.date!),
                      ),
                    ),
                  ),
                  if (p.needsCategory)
                    Builder(
                      builder: (context) {
                        final available = AppScope.of(context).categoryChoices;
                        final current = available.contains(draft.category)
                            ? draft.category
                            : null;
                        return DropdownButtonFormField<String>(
                          initialValue: current,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Which category?',
                            helperText: 'Remembered for this shop next time',
                            isDense: true,
                          ),
                          items: [
                            for (final c in available)
                              DropdownMenuItem(value: c, child: Text(categoryLabel(c))),
                          ],
                          onChanged: (value) {
                            draft.category = value;
                            onChanged();
                          },
                        );
                      },
                    )
                  else if (draft.category != null && draft.type == 'Expense')
                    Text(
                      'Category: ${categoryLabel(draft.category!)}',
                      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                  if (p.ambiguous && draft.type == 'Income')
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Looks like someone paying you back. You will be asked '
                        'right after adding whether it is income.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceTab extends StatefulWidget {
  const _VoiceTab({required this.onAdd});

  final void Function(List<Item>) onAdd;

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
          child: const Text('Check'),
        ),
      ],
    );
  }
}

/// Takes or picks a photo of a bill, reads it on the server, then hands the result to the
/// confirm step, where the user fixes anything the photo got wrong.
class _ReceiptTab extends StatefulWidget {
  const _ReceiptTab({required this.onRead});

  final void Function(List<Item>) onRead;

  @override
  State<_ReceiptTab> createState() => _ReceiptTabState();
}

class _ReceiptTabState extends State<_ReceiptTab> {
  Uint8List? _image;
  bool _busy = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 2000);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _image = bytes;
      _busy = true;
      _error = null;
    });
    if (!mounted) return;
    try {
      final draft = await AppScope.of(context).api
          .readReceipt(bytes, file.mimeType ?? 'image/jpeg');
      final date = draft.date == null ? null : DateTime.parse(draft.date!);
      final when = date == null ? '' : '${date.day}/${date.month}/${date.year}';
      final what = draft.description.replaceAll(RegExp(r'[|;]'), ' ').trim();
      // An unread amount stays empty, so the confirm step asks for it.
      widget.onRead([
        Item(
          'receipt',
          '$when, ${draft.amount?.abs() ?? ''}, ${what.isEmpty ? 'Receipt' : what}',
        ),
      ]);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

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
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('Take photo'),
              ),
            ),
            const SizedBox(width: 10),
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
      ],
    );
  }
}

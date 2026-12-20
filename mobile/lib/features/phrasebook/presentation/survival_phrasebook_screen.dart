import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/audio/vocab_audio_service.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/lingo_motion.dart';
import '../data/survival_phrasebook.dart';

/// Tap-to-Speak 60-phrase Quick Survival Phrasebook (100% offline).
class SurvivalPhrasebookScreen extends StatefulWidget {
  final VocabAudioService? audioService;

  const SurvivalPhrasebookScreen({super.key, this.audioService});

  @override
  State<SurvivalPhrasebookScreen> createState() =>
      _SurvivalPhrasebookScreenState();
}

class _SurvivalPhrasebookScreenState extends State<SurvivalPhrasebookScreen> {
  late final VocabAudioService _audio;
  late final bool _ownsAudio;

  String? _selectedCategory;
  String _query = '';
  Timer? _debounce;
  final Set<String> _pinnedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _ownsAudio = widget.audioService == null;
    _audio = widget.audioService ?? FlutterTtsVocabAudioService();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_ownsAudio) {
      _audio.dispose();
    } else {
      _audio.stop();
    }
    super.dispose();
  }

  List<SurvivalPhrase> get _visible {
    final q = _query.trim().toLowerCase();
    final filtered = kSurvivalPhrases.where((p) {
      if (_selectedCategory != null && p.categoryKey != _selectedCategory) {
        return false;
      }
      if (q.isNotEmpty &&
          !p.english.toLowerCase().contains(q) &&
          !p.vietnamese.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      final ap = _pinnedIds.contains(a.id) ? 0 : 1;
      final bp = _pinnedIds.contains(b.id) ? 0 : 1;
      return ap.compareTo(bp);
    });
    return filtered;
  }

  Future<void> _speak(String text, {bool slow = false}) async {
    LingoHaptics.selection();
    final res = slow ? await _audio.speakSlow(text) : await _audio.speakSentence(text);
    if (!res.ok && mounted && res.errorMessageVi != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(res.errorMessageVi!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = _visible;

    return Scaffold(
      appBar: AppBar(
        title: Text('Sổ tay câu sinh tồn (${items.length})'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Tìm câu cần nói (ví dụ: cà phê, hóa đơn, wifi…)',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 200), () {
                  if (mounted) setState(() => _query = v);
                });
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Tất cả (60)'),
                    selected: _selectedCategory == null,
                    onSelected: (_) => setState(() => _selectedCategory = null),
                  ),
                ),
                for (final entry in kSurvivalCategoryLabels.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _selectedCategory == entry.key,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = entry.key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final p = items[idx];
                final pinned = _pinnedIds.contains(p.id);
                return Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _speak(p.english),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  p.english,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: pinned ? 'Bỏ ghim' : 'Ghim câu hay dùng',
                                icon: Icon(
                                  pinned
                                      ? Icons.push_pin_rounded
                                      : Icons.push_pin_outlined,
                                  size: 20,
                                  color: pinned
                                      ? LingoColors.streakAmber
                                      : colors.onSurfaceVariant,
                                ),
                                onPressed: () {
                                  LingoHaptics.selection();
                                  setState(() {
                                    if (pinned) {
                                      _pinnedIds.remove(p.id);
                                    } else {
                                      _pinnedIds.add(p.id);
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                          Text(
                            p.ipa,
                            style: LingoTypography.ipaStyle(
                              context,
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.vietnamese,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                ),
                                onPressed: () => _speak(p.english),
                                icon: const Icon(Icons.volume_up_rounded, size: 18),
                                label: const Text('Đọc to'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                ),
                                onPressed: () => _speak(p.english, slow: true),
                                icon: const Icon(Icons.slow_motion_video, size: 18),
                                label: const Text('Chậm'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

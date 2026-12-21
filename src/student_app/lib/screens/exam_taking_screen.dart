import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../models/exam_models.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'exam_result_screen.dart';

class ExamTakingScreen extends StatefulWidget {
  final ExamSummary examSummary;

  const ExamTakingScreen({super.key, required this.examSummary});

  @override
  State<ExamTakingScreen> createState() => _ExamTakingScreenState();
}

class _ExamTakingScreenState extends State<ExamTakingScreen> {
  ExamDetail? _exam;
  bool _loading = true;
  String? _error;

  int _currentIndex = 0;
  final Map<int, int> _answers = {}; // questionNo -> 0..3
  final Set<int> _flagged = {};
  final Set<int> _showHintFor = {};

  Timer? _timer;
  int _remainingSeconds = 75 * 60;
  int _totalDurationSeconds = 75 * 60;
  bool _locked = false;
  bool _submitting = false;

  // Thứ tự hiển thị sau khi hoán vị (tính 1 lần khi vào bài) và hoán vị đáp án từng câu.
  // _answers luôn lưu chỉ số đáp án GỐC nên chấm điểm không bị ảnh hưởng.
  List<StudentQuestion> _qs = [];
  final Map<int, List<int>> _optPerm = {}; // questionNo -> [chỉ số gốc ở vị trí hiển thị i]

  List<int> _permOf(StudentQuestion q) =>
      _optPerm[q.no] ?? List<int>.generate(q.options.length, (i) => i);

  void _buildShuffle(List<StudentQuestion> src) {
    final rnd = Random();
    // Hoán vị đáp án
    _optPerm.clear();
    for (final q in src) {
      final p = List<int>.generate(q.options.length, (i) => i);
      if (q.shuffleOptions) p.shuffle(rnd);
      _optPerm[q.no] = p;
    }
    // Gom thành các "khối": Part 5 = 1 câu, Part 6/7 = cả nhóm cùng bài đọc (giữ nguyên thứ tự trong nhóm)
    final units = <List<StudentQuestion>>[];
    for (final q in src) {
      if (q.passageId != null &&
          units.isNotEmpty &&
          units.last.first.passageId == q.passageId) {
        units.last.add(q);
      } else {
        units.add([q]);
      }
    }
    // Chỉ hoán vị các khối mà mọi câu đều bật SHUFFLE_Q, trong cùng một Part, vào đúng các vị trí khối đó chiếm
    final slotsByPart = <int, List<int>>{};
    for (var i = 0; i < units.length; i++) {
      if (units[i].every((q) => q.shuffleQuestion)) {
        slotsByPart.putIfAbsent(units[i].first.part, () => []).add(i);
      }
    }
    final result = List<List<StudentQuestion>>.from(units);
    slotsByPart.forEach((_, slots) {
      final moved = slots.map((s) => units[s]).toList()..shuffle(rnd);
      for (var k = 0; k < slots.length; k++) {
        result[slots[k]] = moved[k];
      }
    });
    _qs = result.expand((u) => u).toList();
  }

  @override
  void initState() {
    super.initState();
    _totalDurationSeconds = widget.examSummary.durationMin * 60;
    _remainingSeconds = _totalDurationSeconds;
    _loadExam();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadExam() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await ApiService.fetchExamDetail(widget.examSummary.id);
      if (!mounted) return;
      _buildShuffle(detail.questions);
      setState(() {
        _exam = detail;
        _totalDurationSeconds = detail.durationMin * 60;
        _remainingSeconds = _totalDurationSeconds;
        _loading = false;
      });
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_remainingSeconds <= 1) {
        t.cancel();
        setState(() {
          _remainingSeconds = 0;
          _locked = true;
        });
        _submitExam(autoTriggered: true);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  String _fmtTimer(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _selectOption(int qNo, int optIdx) {
    if (_locked) return;
    setState(() {
      // Cho phep huy lua chon khi cham lai dap an da chon
      if (_answers[qNo] == optIdx) {
        _answers.remove(qNo);
      } else {
        _answers[qNo] = optIdx;
      }
    });
  }

  void _jumpToPart(int part) {
    if (_exam == null) return;
    final idx = _qs.indexWhere((q) => q.part == part);
    if (idx != -1) setState(() => _currentIndex = idx);
  }

  void _openNavigatorAndSubmitModal() {
    if (_exam == null) return;
    final total = _qs.length;
    final answeredCount = _answers.length;
    final unansweredCount = total - answeredCount;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  color: AppColors.warningSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.warning_amber_rounded,
                    color: AppColors.warningMain, size: 28),
              ),
              const SizedBox(height: 10),
              const Text(
                'Xác nhận nộp bài?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (unansweredCount > 0)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warningBorder),
                  ),
                  child: Text(
                    'Bạn vẫn còn $unansweredCount câu chưa hoàn thành. Hãy kiểm tra lại trước khi gửi bài làm.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _StatPill('$answeredCount', 'Đã làm',
                        AppColors.successSoft, AppColors.successText),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatPill('$unansweredCount', 'Chưa làm',
                        AppColors.warningSoft, AppColors.warningText),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatPill('${_flagged.length}', 'Đánh dấu',
                        AppColors.brandSoft, AppColors.brandPrimary),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderDefault),
                  ),
                  child: GridView.builder(
                    controller: scrollCtrl,
                    itemCount: total,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 6,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.15,
                    ),
                    itemBuilder: (_, idx) {
                      final q = _qs[idx];
                      final isAnswered = _answers.containsKey(q.no);
                      final isFlag = _flagged.contains(q.no);
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() => _currentIndex = idx);
                        },
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isFlag
                                ? AppColors.brandSoft
                                : (isAnswered
                                    ? AppColors.brandPrimary
                                    : AppColors.bgSurface),
                            borderRadius: BorderRadius.circular(9),
                            border: isFlag
                                ? Border.all(
                                    color: AppColors.brandPrimary, width: 1.5)
                                : (isAnswered
                                    ? null
                                    : Border.all(
                                        color: const Color(0xFFF59E0B),
                                        width: 1.5)),
                          ),
                          child: Text(
                            '${q.no}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isFlag
                                  ? const Color(0xFF1D4ED8)
                                  : (isAnswered
                                      ? Colors.white
                                      : AppColors.warningText),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _submitting
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _submitExam();
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brandPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Nộp bài ngay',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.bgMuted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Quay lại làm tiếp',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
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

  Future<void> _submitExam({bool autoTriggered = false}) async {
    if (_exam == null || _submitting) return;
    _timer?.cancel();
    setState(() {
      _submitting = true;
      _locked = true;
    });

    final spent = (_totalDurationSeconds - _remainingSeconds).clamp(0, _totalDurationSeconds);
    final payloadAnswers = <int, int?>{};
    for (final q in _qs) {
      payloadAnswers[q.no] = _answers[q.no];
    }

    try {
      final result = await ApiService.submitExam(
        examId: _exam!.id,
        durationSeconds: spent,
        answers: payloadAnswers,
      );
      if (!mounted) return;
      if (autoTriggered) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hết giờ làm bài! Hệ thống đã tự động thu bài.')),
        );
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ExamResultScreen(result: result)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi nộp bài: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.bgCanvas,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null || _exam == null || _qs.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.bgCanvas,
        appBar: AppBar(title: Text(widget.examSummary.name)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error ?? 'Đề thi chưa có câu hỏi'),
                const SizedBox(height: 12),
                FilledButton(onPressed: _loadExam, child: const Text('Tải lại')),
              ],
            ),
          ),
        ),
      );
    }

    final qs = _qs;
    final q = qs[_currentIndex];
    final total = qs.length;
    final isLowTime = _remainingSeconds <= 5 * 60;
    final isFlagged = _flagged.contains(q.no);
    final showHint = _showHintFor.contains(q.no);

    // Group sibling questions sharing the same passage (Part 6 & 7)
    final groupQuestions = q.passageId == null
        ? <StudentQuestion>[]
        : qs.where((item) => item.passageId == q.passageId).toList();

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
            // Exam Top Bar
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              color: AppColors.bgSurface,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Row(
                      children: [
                        const Icon(Icons.chevron_left_rounded,
                            color: AppColors.textPrimary),
                        const SizedBox(width: 2),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: Text(
                            _exam!.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isLowTime
                          ? AppColors.dangerSoft
                          : AppColors.brandSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: isLowTime
                          ? Border.all(color: AppColors.dangerMain)
                          : null,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isLowTime
                              ? Icons.warning_amber_rounded
                              : Icons.access_time_rounded,
                          size: 14,
                          color: isLowTime
                              ? AppColors.dangerMain
                              : AppColors.brandPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _fmtTimer(_remainingSeconds),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isLowTime
                                ? AppColors.dangerMain
                                : AppColors.brandPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: _openNavigatorAndSubmitModal,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandPrimary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Nộp bài',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),

            // Part Tabs & Progress
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                color: AppColors.bgSurface,
                border: Border(
                  top: BorderSide(color: AppColors.borderDefault),
                  bottom: BorderSide(color: AppColors.borderDefault),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [5, 6, 7].map((p) {
                          final active = q.part == p;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () => _jumpToPart(p),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppColors.textPrimary
                                      : AppColors.bgMuted,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Part $p',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: active
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      Text(
                        'Câu ${q.no} • Đã làm ${_answers.length}/$total',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (_answers.length / total).clamp(0.02, 1.0),
                      minHeight: 5,
                      backgroundColor: AppColors.borderDefault,
                      color: AppColors.brandPrimary,
                    ),
                  ),
                ],
              ),
            ),

            // Main Content
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                children: [
                  if (isLowTime) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              size: 16, color: AppColors.dangerMain),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Sắp hết giờ! Bài sẽ tự động nộp khi đồng hồ về 00:00.',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.dangerText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Passage Card for Part 6 & Part 7
                  if (q.part != 5 && q.passage.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.bgSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.borderStrong),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            q.passageTitle.isNotEmpty
                                ? q.passageTitle
                                : 'Reading Passage (Part ${q.part})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brandPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: SingleChildScrollView(
                              child: Text(
                                q.passage,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.48,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (groupQuestions.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            const Text(
                              'Câu:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ...groupQuestions.map((gq) {
                              final active = gq.no == q.no;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  onTap: () {
                                    final idx =
                                        qs.indexWhere((x) => x.no == gq.no);
                                    if (idx != -1) {
                                      setState(() => _currentIndex = idx);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AppColors.brandPrimary
                                          : AppColors.bgSurface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: active
                                            ? AppColors.brandPrimary
                                            : AppColors.borderStrong,
                                      ),
                                    ),
                                    child: Text(
                                      '${gq.no}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: active
                                            ? Colors.white
                                            : const Color(0xFF334155),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],

                  // Question Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.bgSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.borderDefault),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.brandSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Câu ${q.no} • Part ${q.part}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brandPrimary,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      if (showHint) {
                                        _showHintFor.remove(q.no);
                                      } else {
                                        _showHintFor.add(q.no);
                                      }
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: AppColors.warningSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(Icons.lightbulb_outline_rounded,
                                            size: 14,
                                            color: AppColors.warningMain),
                                        SizedBox(width: 4),
                                        Text(
                                          'Gợi ý',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.warningText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      if (isFlagged) {
                                        _flagged.remove(q.no);
                                      } else {
                                        _flagged.add(q.no);
                                      }
                                    });
                                  },
                                  child: Icon(
                                    isFlagged
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    color: isFlagged
                                        ? AppColors.brandPrimary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          q.text,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Chạm lại đáp án đã chọn nếu muốn hủy lựa chọn.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4 Answer Options
                  ...List.generate(q.options.length, (i) {
                    const letters = ['A', 'B', 'C', 'D'];
                    final orig = _permOf(q)[i]; // chỉ số đáp án gốc đang hiển thị ở vị trí i
                    final selected = _answers[q.no] == orig;
                    final Color cardBg = selected
                        ? AppColors.brandSoft
                        : AppColors.bgSurface;
                    Color borderCol = selected
                        ? AppColors.brandPrimary
                        : AppColors.borderDefault;
                    Color badgeBg = selected
                        ? AppColors.brandPrimary
                        : AppColors.bgMuted;
                    Color badgeFg = selected
                        ? Colors.white
                        : const Color(0xFF334155);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () => _selectOption(q.no, orig),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: borderCol,
                              width: selected ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  letters[i],
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  q.options[orig],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                  // Không hiển thị đúng/sai khi đang làm bài: chỉ xem ở màn Kết quả.
                  if (showHint && q.hint.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warningBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warningBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.lightbulb_outline_rounded,
                              size: 16, color: AppColors.warningMain),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Gợi ý: ${q.hint}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Exam Bottom Bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: AppColors.bgSurface,
                border: Border(top: BorderSide(color: AppColors.borderDefault)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FilledButton.tonal(
                    onPressed: _currentIndex > 0
                        ? () => setState(() => _currentIndex--)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.bgMuted,
                      foregroundColor: const Color(0xFF334155),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('← Trước',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openNavigatorAndSubmitModal,
                    icon: const Icon(Icons.grid_view_rounded, size: 16),
                    label: Text(
                      '${_answers.length} / $total',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.borderStrong),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: _currentIndex < total - 1
                        ? () => setState(() => _currentIndex++)
                        : _openNavigatorAndSubmitModal,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _currentIndex < total - 1 ? 'Tiếp →' : 'Nộp bài',
                      style: const TextStyle(fontWeight: FontWeight.w600),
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

class _StatPill extends StatelessWidget {
  final String value;
  final String label;
  final Color bg;
  final Color fg;

  const _StatPill(this.value, this.label, this.bg, this.fg);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

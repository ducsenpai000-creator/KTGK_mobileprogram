import 'package:flutter/material.dart';
import '../models/exam_models.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'exam_result_screen.dart';
import 'exam_taking_screen.dart';

class ExamListScreen extends StatefulWidget {
  const ExamListScreen({super.key});

  @override
  State<ExamListScreen> createState() => _ExamListScreenState();
}

class _ExamListScreenState extends State<ExamListScreen> {
  List<ExamSummary> _exams = [];
  bool _loading = true;
  String? _error;
  int _filterIdx = 0; // 0=Tat ca, 1=Dang mo, 2=Da nop
  int _navIdx = 0;
  final Map<String, SubmitExamResult> _completedResults = {};

  @override
  void initState() {
    super.initState();
    _loadExams();
  }

  Future<void> _loadExams() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.fetchPublishedExams();
      if (!mounted) return;
      setState(() {
        _exams = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _openServerConfig() {
    final ctrl = TextEditingController(text: ApiService.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cấu hình Backend URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Genymotion dùng 10.0.3.2:8000\nAndroid Studio AVD dùng 10.0.2.2:8000\nMáy thật dùng IP LAN của PC.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'API Base URL',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              ApiService.baseUrl = ctrl.text.trim();
              Navigator.pop(ctx);
              _loadExams();
            },
            child: const Text('Lưu & Tải lại'),
          ),
        ],
      ),
    );
  }

  Future<void> _startExam(ExamSummary exam) async {
    final result = await Navigator.push<SubmitExamResult>(
      context,
      MaterialPageRoute(
        builder: (_) => ExamTakingScreen(examSummary: exam),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _completedResults[exam.id] = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _exams.where((e) {
      final done = _completedResults.containsKey(e.id);
      if (_filterIdx == 1) return !done;
      if (_filterIdx == 2) return done;
      return true;
    }).toList();

    final avgScore = _completedResults.isEmpty
        ? '425'
        : (_completedResults.values
                    .map((r) => r.estimatedScore)
                    .reduce((a, b) => a + b) /
                _completedResults.length)
            .round()
            .toString();

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadExams,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              // Greeting Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Xin chào, Minh Đức 👋',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'MSSV: 2386400013 • TOEIC Reading',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _CircleIconBtn(
                        icon: Icons.dns_outlined,
                        tooltip: 'Đổi IP Backend',
                        onTap: _openServerConfig,
                      ),
                      const SizedBox(width: 8),
                      _CircleIconBtn(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Thông báo',
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Có ${_exams.length} đề thi đang mở. Chúc bạn thi tốt!',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Hero Summary Card
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                  color: AppColors.brandDark,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _HeroStat(value: '${_exams.length}', label: 'Đề đang mở'),
                    _HeroStat(value: avgScore, label: 'Điểm TB Reading'),
                    _HeroStat(
                      value: '${_completedResults.length}',
                      label: 'Đã hoàn thành',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChipBtn(
                      label: 'Tất cả (${_exams.length})',
                      active: _filterIdx == 0,
                      onTap: () => setState(() => _filterIdx = 0),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipBtn(
                      label:
                          'Đang mở (${_exams.where((e) => !_completedResults.containsKey(e.id)).length})',
                      active: _filterIdx == 1,
                      onTap: () => setState(() => _filterIdx = 1),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipBtn(
                      label: 'Đã nộp (${_completedResults.length})',
                      active: _filterIdx == 2,
                      onTap: () => setState(() => _filterIdx = 2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chưa kết nối được Backend FastAPI',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.dangerText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'URL hiện tại: ${ApiService.baseUrl}\n$_error',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          FilledButton(
                            onPressed: _loadExams,
                            child: const Text('Thử lại'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _openServerConfig,
                            child: const Text('Đổi IP Server'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      'Không có đề thi nào trong mục này.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                ...filtered.map((exam) {
                  final prevRes = _completedResults[exam.id];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _ExamCard(
                      exam: exam,
                      completedResult: prevRes,
                      onStart: () => _startExam(exam),
                      onViewResult: prevRes == null
                          ? null
                          : () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ExamResultScreen(result: prevRes),
                                ),
                              );
                            },
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _navIdx,
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.bgSurface,
        selectedItemColor: AppColors.brandPrimary,
        unselectedItemColor: AppColors.textSecondary,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        onTap: (i) {
          setState(() => _navIdx = i);
          if (i == 1 || i == 2) {
            if (_completedResults.isNotEmpty) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ExamResultScreen(
                    result: _completedResults.values.last,
                  ),
                ),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Hãy hoàn thành ít nhất 1 đề thi để xem kết quả.'),
                ),
              );
            }
          }
        },
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined), label: 'Đề thi'),
          BottomNavigationBarItem(
              icon: Icon(Icons.history_rounded), label: 'Lịch sử'),
          BottomNavigationBarItem(
              icon: Icon(Icons.bar_chart_rounded), label: 'Thống kê'),
          BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded), label: 'Cá nhân'),
        ],
      ),
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.borderDefault),
          ),
          child: Icon(icon, size: 19, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String value;
  final String label;

  const _HeroStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Color(0xFFBFDBFE),
          ),
        ),
      ],
    );
  }
}

class _FilterChipBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterChipBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.brandPrimary : AppColors.bgSurface,
          borderRadius: BorderRadius.circular(999),
          border: active ? null : Border.all(color: AppColors.borderDefault),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  final ExamSummary exam;
  final SubmitExamResult? completedResult;
  final VoidCallback onStart;
  final VoidCallback? onViewResult;

  const _ExamCard({
    required this.exam,
    this.completedResult,
    required this.onStart,
    this.onViewResult,
  });

  @override
  Widget build(BuildContext context) {
    final isDone = completedResult != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderDefault),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isDone ? AppColors.bgMuted : AppColors.successSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isDone ? 'Đã hoàn thành' : '● Đang mở',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color:
                        isDone ? const Color(0xFF475569) : AppColors.successText,
                  ),
                ),
              ),
              const Text(
                'Part 5 • 6 • 7',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            exam.name,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.access_time_rounded,
                  size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Text(
                '${exam.durationMin} phút',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 14),
              const Icon(Icons.description_outlined,
                  size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Text(
                '${exam.questionCount} câu',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              if (completedResult != null) ...[
                const SizedBox(width: 14),
                Text(
                  '${completedResult!.correct}/${completedResult!.totalQuestions}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brandPrimary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: FilledButton(
                    onPressed: onStart,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: Text(
                      isDone ? 'Thi lại đề này' : 'Bắt đầu thi ngay',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              if (onViewResult != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 42,
                  child: OutlinedButton(
                    onPressed: onViewResult,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.brandSoft,
                      side: const BorderSide(color: AppColors.brandPrimary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: const Text(
                      'Xem kết quả',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brandPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

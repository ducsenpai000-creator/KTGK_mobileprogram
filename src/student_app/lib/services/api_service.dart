import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/exam_models.dart';

class ApiService {
  // Genymotion routes host localhost via 10.0.3.2; Android Studio AVD uses 10.0.2.2
  static String baseUrl = _defaultBaseUrl();

  static String _defaultBaseUrl() {
    if (kIsWeb) return 'http://localhost:8000/api/v1';
    try {
      if (Platform.isAndroid) return 'http://10.0.3.2:8000/api/v1';
    } catch (_) {}
    return 'http://localhost:8000/api/v1';
  }

  static Future<List<ExamSummary>> fetchPublishedExams() async {
    final res = await http
        .get(Uri.parse('$baseUrl/student/exams'))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) {
      throw Exception('Lỗi tải danh sách đề (${res.statusCode})');
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return list
        .map((e) => ExamSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<ExamDetail> fetchExamDetail(
    String examId, {
    bool includeAnswers = false,
  }) async {
    final res = await http
        .get(Uri.parse(
            '$baseUrl/student/exams/$examId?includeAnswers=$includeAnswers'))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Không thể tải nội dung đề thi (${res.statusCode})');
    }
    return ExamDetail.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  static Future<CheckAnswerResult> checkAnswer({
    required String examId,
    required int questionNo,
    required int selected,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/student/exams/$examId/check'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'questionNo': questionNo, 'selected': selected}),
        )
        .timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) {
      throw Exception('Lỗi kiểm tra đáp án (${res.statusCode})');
    }
    return CheckAnswerResult.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  static Future<SubmitExamResult> submitExam({
    required String examId,
    required int durationSeconds,
    required Map<int, int?> answers,
    String studentId = '2386400013',
    String studentName = 'Trần Minh Đức',
  }) async {
    final payload = {
      'studentId': studentId,
      'studentName': studentName,
      'durationSeconds': durationSeconds,
      'answers': answers.map((k, v) => MapEntry(k.toString(), v)),
    };
    final res = await http
        .post(
          Uri.parse('$baseUrl/student/exams/$examId/submit'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Lỗi nộp bài (${res.statusCode})');
    }
    return SubmitExamResult.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }
}

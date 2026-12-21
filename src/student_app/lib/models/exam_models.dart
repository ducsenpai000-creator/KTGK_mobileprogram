class ExamSummary {
  final String id;
  final String name;
  final String? description;
  final int durationMin;
  final String status;
  final int questionCount;

  ExamSummary({
    required this.id,
    required this.name,
    this.description,
    required this.durationMin,
    required this.status,
    required this.questionCount,
  });

  factory ExamSummary.fromJson(Map<String, dynamic> j) => ExamSummary(
        id: j['id'].toString(),
        name: j['name'] ?? 'TOEIC Reading Test',
        description: j['description'],
        durationMin: j['durationMin'] ?? 75,
        status: j['status'] ?? 'published',
        questionCount: j['questionCount'] ?? 100,
      );
}

class StudentQuestion {
  final int no;
  final int part;
  final int? passageId;
  final String passageTitle;
  final String passage;
  final String text;
  final List<String> options;
  final int? correct;
  final String hint;
  final bool shuffleQuestion;
  final bool shuffleOptions;

  StudentQuestion({
    this.shuffleQuestion = false,
    this.shuffleOptions = false,
    required this.no,
    required this.part,
    this.passageId,
    required this.passageTitle,
    required this.passage,
    required this.text,
    required this.options,
    this.correct,
    required this.hint,
  });

  factory StudentQuestion.fromJson(Map<String, dynamic> j) => StudentQuestion(
        no: j['no'],
        part: j['part'],
        passageId: j['passageId'],
        passageTitle: j['passageTitle'] ?? '',
        passage: j['passage'] ?? '',
        text: j['text'] ?? '',
        options: List<String>.from(j['options'] ?? const []),
        correct: j['correct'],
        hint: j['hint'] ?? '',
        shuffleQuestion: j['shuffleQuestion'] == true,
        shuffleOptions: j['shuffleOptions'] == true,
      );
}

class ExamDetail {
  final String id;
  final String name;
  final int durationMin;
  final int questionCount;
  final List<StudentQuestion> questions;

  ExamDetail({
    required this.id,
    required this.name,
    required this.durationMin,
    required this.questionCount,
    required this.questions,
  });

  factory ExamDetail.fromJson(Map<String, dynamic> j) => ExamDetail(
        id: j['id'].toString(),
        name: j['name'] ?? '',
        durationMin: j['durationMin'] ?? 75,
        questionCount: j['questionCount'] ?? 100,
        questions: (j['questions'] as List<dynamic>? ?? [])
            .map((e) => StudentQuestion.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class CheckAnswerResult {
  final int questionNo;
  final int selected;
  final int correct;
  final String correctLetter;
  final bool isCorrect;
  final String hint;

  CheckAnswerResult({
    required this.questionNo,
    required this.selected,
    required this.correct,
    required this.correctLetter,
    required this.isCorrect,
    required this.hint,
  });

  factory CheckAnswerResult.fromJson(Map<String, dynamic> j) =>
      CheckAnswerResult(
        questionNo: j['questionNo'],
        selected: j['selected'],
        correct: j['correct'],
        correctLetter: j['correctLetter'] ?? 'A',
        isCorrect: j['isCorrect'] ?? false,
        hint: j['hint'] ?? '',
      );
}

class PartBreakdown {
  final int part;
  final int correct;
  final int total;

  PartBreakdown({required this.part, required this.correct, required this.total});

  factory PartBreakdown.fromJson(Map<String, dynamic> j) => PartBreakdown(
        part: j['part'],
        correct: j['correct'],
        total: j['total'],
      );
}

class QuestionReview {
  final int no;
  final int part;
  final int? selected;
  final int correct;
  final bool isCorrect;
  final String hint;

  QuestionReview({
    required this.no,
    required this.part,
    this.selected,
    required this.correct,
    required this.isCorrect,
    required this.hint,
  });

  factory QuestionReview.fromJson(Map<String, dynamic> j) => QuestionReview(
        no: j['no'],
        part: j['part'],
        selected: j['selected'],
        correct: j['correct'],
        isCorrect: j['isCorrect'] ?? false,
        hint: j['hint'] ?? '',
      );
}

class SubmitExamResult {
  final int attemptId;
  final String examId;
  final String examName;
  final String studentId;
  final String studentName;
  final int totalQuestions;
  final int correct;
  final int wrong;
  final int skipped;
  final double accuracy;
  final int estimatedScore;
  final int durationSeconds;
  final List<PartBreakdown> byPart;
  final List<QuestionReview> details;

  SubmitExamResult({
    required this.attemptId,
    required this.examId,
    required this.examName,
    required this.studentId,
    required this.studentName,
    required this.totalQuestions,
    required this.correct,
    required this.wrong,
    required this.skipped,
    required this.accuracy,
    required this.estimatedScore,
    required this.durationSeconds,
    required this.byPart,
    required this.details,
  });

  factory SubmitExamResult.fromJson(Map<String, dynamic> j) =>
      SubmitExamResult(
        attemptId: j['attemptId'] ?? 0,
        examId: j['examId'].toString(),
        examName: j['examName'] ?? '',
        studentId: j['studentId'] ?? '2386400013',
        studentName: j['studentName'] ?? 'Trần Minh Đức',
        totalQuestions: j['totalQuestions'] ?? 100,
        correct: j['correct'] ?? 0,
        wrong: j['wrong'] ?? 0,
        skipped: j['skipped'] ?? 0,
        accuracy: (j['accuracy'] as num?)?.toDouble() ?? 0.0,
        estimatedScore: j['estimatedScore'] ?? 5,
        durationSeconds: j['durationSeconds'] ?? 0,
        byPart: (j['byPart'] as List<dynamic>? ?? [])
            .map((e) => PartBreakdown.fromJson(e as Map<String, dynamic>))
            .toList(),
        details: (j['details'] as List<dynamic>? ?? [])
            .map((e) => QuestionReview.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

"""
Student API routes for TOEIC Reading Mobile App.

Endpoints (under /api/v1/student):
  GET  /student/exams                Chỉ trả về đề thi đã xuất bản (published)
  GET  /student/exams/{exam_id}      Nội dung đề thi cho sinh viên (không lộ đáp án đúng)
  POST /student/exams/{exam_id}/submit Chấm điểm tự động (Đúng / Sai / Bỏ qua / Điểm 495)
  GET  /student/attempts/{attempt_id} Xem chi tiết kết quả & giải thích
"""

from __future__ import annotations

from collections import defaultdict

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.toeic_db import get_session
from app.toeic_models import (
    AttemptAnswer,
    AttemptQuestionReviewDTO,
    CheckAnswerPayload,
    CheckAnswerResultDTO,
    Exam,
    ExamAttempt,
    ExamStudentDetailDTO,
    ExamSummaryDTO,
    PartBreakdownDTO,
    Passage,
    Question,
    QuestionStudentDTO,
    SubmitExamPayload,
    SubmitExamResultDTO,
    utcnow,
)

INDEX_TO_LETTER = ("A", "B", "C", "D")

router = APIRouter(prefix="/student", tags=["student"])


def estimate_toeic_reading_score(correct: int, total: int) -> int:
    """Estimate TOEIC Reading scaled score (5..495) linearly from accuracy."""
    if total <= 0:
        return 5
    ratio = max(0.0, min(1.0, correct / total))
    return max(5, min(495, int(round(5 + ratio * 490))))


@router.get("/exams", response_model=list[ExamSummaryDTO])
def list_published_exams(session: Session = Depends(get_session)) -> list[ExamSummaryDTO]:
    exams = session.exec(
        select(Exam)
        .where(Exam.status == "published")
        .order_by(Exam.published_at.desc(), Exam.created_at.desc())
    ).all()
    out: list[ExamSummaryDTO] = []
    for e in exams:
        q_count = len(session.exec(select(Question.id).where(Question.exam_id == e.id)).all())
        out.append(
            ExamSummaryDTO(
                id=str(e.id),
                name=e.name,
                description=e.description,
                durationMin=e.duration_min,
                status="published",
                questionCount=q_count,
                sourceFilename=e.source_filename,
                createdAt=e.created_at,
                publishedAt=e.published_at,
            )
        )
    return out


@router.get("/exams/{exam_id}", response_model=ExamStudentDetailDTO)
def get_exam_for_student(
    exam_id: int,
    includeAnswers: bool = False,
    session: Session = Depends(get_session),
) -> ExamStudentDetailDTO:
    exam = session.get(Exam, exam_id)
    if not exam or exam.status != "published":
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Đề thi không tồn tại hoặc chưa được giảng viên xuất bản",
        )

    passages = session.exec(select(Passage).where(Passage.exam_id == exam.id)).all()
    passage_map = {p.id: p for p in passages}
    questions = session.exec(
        select(Question)
        .where(Question.exam_id == exam.id)
        .order_by(Question.question_no)
    ).all()

    q_dtos: list[QuestionStudentDTO] = []
    for q in questions:
        p = passage_map.get(q.passage_id) if q.passage_id else None
        q_dtos.append(
            QuestionStudentDTO(
                no=q.question_no,
                part=q.part,  # type: ignore[arg-type]
                passageId=q.passage_id,
                passageTitle=p.title if p else "",
                passage=p.content if p else "",
                text=q.question_text,
                options=[q.option_a, q.option_b, q.option_c, q.option_d],
                correct=None,  # không bao giờ trả đáp án khi làm bài (kể cả includeAnswers=true)
                hint=q.hint or "",
                shuffleQuestion=q.shuffle_question,
                shuffleOptions=q.shuffle_options,
            )
        )

    return ExamStudentDetailDTO(
        id=str(exam.id),
        name=exam.name,
        durationMin=exam.duration_min,
        questionCount=len(q_dtos),
        questions=q_dtos,
    )


@router.post("/exams/{exam_id}/check", response_model=CheckAnswerResultDTO)
def check_single_answer(
    exam_id: int,
    payload: CheckAnswerPayload,
    session: Session = Depends(get_session),
) -> CheckAnswerResultDTO:
    """ĐÃ TẮT: không cho kiểm tra đúng/sai khi đang làm bài (chỉ xem ở kết quả sau khi nộp)."""
    raise HTTPException(
        status_code=status.HTTP_410_GONE,
        detail="Chức năng kiểm tra đáp án khi đang làm bài đã bị tắt",
    )


@router.post("/exams/{exam_id}/submit", response_model=SubmitExamResultDTO, status_code=status.HTTP_201_CREATED)
def submit_exam(
    exam_id: int,
    payload: SubmitExamPayload,
    session: Session = Depends(get_session),
) -> SubmitExamResultDTO:
    exam = session.get(Exam, exam_id)
    if not exam or exam.status != "published":
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Đề thi không tồn tại hoặc chưa mở",
        )

    questions = session.exec(
        select(Question)
        .where(Question.exam_id == exam.id)
        .order_by(Question.question_no)
    ).all()
    if not questions:
        raise HTTPException(status_code=400, detail="Đề thi không có câu hỏi")

    correct_cnt = 0
    wrong_cnt = 0
    skipped_cnt = 0
    by_part_total: dict[int, int] = defaultdict(int)
    by_part_correct: dict[int, int] = defaultdict(int)

    answer_rows: list[AttemptAnswer] = []
    details: list[AttemptQuestionReviewDTO] = []

    for q in questions:
        by_part_total[q.part] += 1
        raw_sel = payload.answers.get(str(q.question_no))
        selected = raw_sel if raw_sel in (0, 1, 2, 3) else None

        if selected is None:
            skipped_cnt += 1
            is_correct = False
        elif selected == q.correct_answer:
            correct_cnt += 1
            by_part_correct[q.part] += 1
            is_correct = True
        else:
            wrong_cnt += 1
            is_correct = False

        answer_rows.append(
            AttemptAnswer(
                attempt_id=0,  # filled after flush
                question_id=q.id,  # type: ignore[arg-type]
                question_no=q.question_no,
                selected_option=selected,
                is_correct=is_correct,
            )
        )
        details.append(
            AttemptQuestionReviewDTO(
                no=q.question_no,
                part=q.part,  # type: ignore[arg-type]
                selected=selected,
                correct=q.correct_answer,
                isCorrect=is_correct,
                hint=q.hint or "",
            )
        )

    total_q = len(questions)
    score = estimate_toeic_reading_score(correct_cnt, total_q)
    submitted_at = utcnow()

    attempt = ExamAttempt(
        exam_id=exam.id,  # type: ignore[arg-type]
        student_id=payload.studentId.strip() or "2386400013",
        student_name=payload.studentName.strip() or "Sinh viên",
        started_at=submitted_at,
        submitted_at=submitted_at,
        duration_seconds=payload.durationSeconds,
        total_questions=total_q,
        correct_count=correct_cnt,
        wrong_count=wrong_cnt,
        skipped_count=skipped_cnt,
        estimated_score=score,
    )
    session.add(attempt)
    session.flush()

    for row in answer_rows:
        row.attempt_id = attempt.id  # type: ignore[assignment]
        session.add(row)

    session.commit()
    session.refresh(attempt)

    return SubmitExamResultDTO(
        attemptId=attempt.id,  # type: ignore[arg-type]
        examId=str(exam.id),
        examName=exam.name,
        studentId=attempt.student_id,
        studentName=attempt.student_name,
        totalQuestions=total_q,
        correct=correct_cnt,
        wrong=wrong_cnt,
        skipped=skipped_cnt,
        accuracy=round((correct_cnt / total_q) * 100, 1),
        estimatedScore=score,
        durationSeconds=attempt.duration_seconds,
        submittedAt=attempt.submitted_at,
        byPart=[
            PartBreakdownDTO(part=p, correct=by_part_correct[p], total=by_part_total[p])  # type: ignore[arg-type]
            for p in (5, 6, 7)
            if by_part_total[p] > 0
        ],
        details=details,
    )


@router.get("/attempts/{attempt_id}", response_model=SubmitExamResultDTO)
def get_attempt_result(
    attempt_id: int,
    session: Session = Depends(get_session),
) -> SubmitExamResultDTO:
    attempt = session.get(ExamAttempt, attempt_id)
    if not attempt:
        raise HTTPException(status_code=404, detail="Không tìm thấy kết quả bài thi")

    exam = session.get(Exam, attempt.exam_id)
    questions = session.exec(
        select(Question).where(Question.exam_id == attempt.exam_id)
    ).all()
    q_by_id = {q.id: q for q in questions}

    answers = session.exec(
        select(AttemptAnswer)
        .where(AttemptAnswer.attempt_id == attempt.id)
        .order_by(AttemptAnswer.question_no)
    ).all()

    by_part_total: dict[int, int] = defaultdict(int)
    by_part_correct: dict[int, int] = defaultdict(int)
    details: list[AttemptQuestionReviewDTO] = []

    for a in answers:
        q = q_by_id.get(a.question_id)
        if not q:
            continue
        by_part_total[q.part] += 1
        if a.is_correct:
            by_part_correct[q.part] += 1
        details.append(
            AttemptQuestionReviewDTO(
                no=q.question_no,
                part=q.part,  # type: ignore[arg-type]
                selected=a.selected_option,
                correct=q.correct_answer,
                isCorrect=a.is_correct,
                hint=q.hint or "",
            )
        )

    return SubmitExamResultDTO(
        attemptId=attempt.id,  # type: ignore[arg-type]
        examId=str(attempt.exam_id),
        examName=exam.name if exam else f"Exam #{attempt.exam_id}",
        studentId=attempt.student_id,
        studentName=attempt.student_name,
        totalQuestions=attempt.total_questions,
        correct=attempt.correct_count,
        wrong=attempt.wrong_count,
        skipped=attempt.skipped_count,
        accuracy=round((attempt.correct_count / max(1, attempt.total_questions)) * 100, 1),
        estimatedScore=attempt.estimated_score,
        durationSeconds=attempt.duration_seconds,
        submittedAt=attempt.submitted_at,
        byPart=[
            PartBreakdownDTO(part=p, correct=by_part_correct[p], total=by_part_total[p])  # type: ignore[arg-type]
            for p in (5, 6, 7)
            if by_part_total[p] > 0
        ],
        details=details,
    )

"""
Teacher API routes for TOEIC Reading Exam management.

Endpoints (under /api/v1/exams):
  GET    /exams                          Danh sách đề thi
  POST   /exams/import                   Upload file .docx hoặc .pdf (validate chặt, rollback nếu lỗi)
  GET    /exams/{exam_id}                Xem trước chi tiết đề thi (đủ câu hỏi & passage)
  PUT    /exams/{exam_id}                Cập nhật metadata hoặc danh sách câu hỏi
  PUT    /exams/{exam_id}/questions/{no} Cập nhật 1 câu hỏi cụ thể
  POST   /exams/{exam_id}/publish        Xuất bản / kích hoạt ca thi
  POST   /exams/{exam_id}/unpublish      Tạm đóng ca thi (chuyển về nháp)
  DELETE /exams/{exam_id}                Xóa đề thi
  GET    /exams/{exam_id}/stats          Thống kê lượt làm, điểm TB, Top 10 câu sai nhiều nhất
"""

from __future__ import annotations

import os
from collections import Counter

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from sqlmodel import Session, select

from app.api.deps import get_current_active_superuser
from app.services.docx_parser import parse_toeic_file
from app.toeic_db import get_session
from app.toeic_models import (
    AttemptAnswer,
    Exam,
    ExamAttempt,
    ExamDetailDTO,
    ExamStatsDTO,
    ExamSummaryDTO,
    ExamUpdatePayload,
    Passage,
    Question,
    QuestionDTO,
    QuestionUpdatePayload,
    WrongQuestionStatDTO,
    utcnow,
)

router = APIRouter(prefix="/exams", tags=["exams"])

MSSV_TAG_PREFIX = os.getenv("MSSV_TAG_PREFIX", "2386400013")


def _to_summary(exam: Exam, question_count: int) -> ExamSummaryDTO:
    return ExamSummaryDTO(
        id=str(exam.id),
        name=exam.name,
        description=exam.description,
        durationMin=exam.duration_min,
        status="published" if exam.status == "published" else "draft",
        questionCount=question_count,
        sourceFilename=exam.source_filename,
        createdAt=exam.created_at,
        publishedAt=exam.published_at,
    )


def _load_exam_detail(session: Session, exam: Exam) -> ExamDetailDTO:
    passages = session.exec(
        select(Passage).where(Passage.exam_id == exam.id)
    ).all()
    passage_map = {p.id: p for p in passages}

    questions = session.exec(
        select(Question)
        .where(Question.exam_id == exam.id)
        .order_by(Question.question_no)
    ).all()

    q_dtos: list[QuestionDTO] = []
    for q in questions:
        p = passage_map.get(q.passage_id) if q.passage_id else None
        q_dtos.append(
            QuestionDTO(
                no=q.question_no,
                part=q.part,  # type: ignore[arg-type]
                passageId=q.passage_id,
                passageTitle=p.title if p else "",
                passage=p.content if p else "",
                text=q.question_text,
                options=[q.option_a, q.option_b, q.option_c, q.option_d],
                correct=q.correct_answer,
                hint=q.hint or "",
                shuffleQuestion=q.shuffle_question,
                shuffleOptions=q.shuffle_options,
            )
        )

    return ExamDetailDTO(
        id=str(exam.id),
        name=exam.name,
        description=exam.description,
        durationMin=exam.duration_min,
        status="published" if exam.status == "published" else "draft",
        questionCount=len(q_dtos),
        sourceFilename=exam.source_filename,
        createdAt=exam.created_at,
        publishedAt=exam.published_at,
        questions=q_dtos,
    )


@router.get("", response_model=list[ExamSummaryDTO])
def list_exams(session: Session = Depends(get_session)) -> list[ExamSummaryDTO]:
    exams = session.exec(select(Exam).order_by(Exam.created_at.desc())).all()
    out: list[ExamSummaryDTO] = []
    for e in exams:
        q_count = len(
            session.exec(select(Question.id).where(Question.exam_id == e.id)).all()
        )
        out.append(_to_summary(e, q_count))
    return out


@router.post("/import", dependencies=[Depends(get_current_active_superuser)], response_model=ExamDetailDTO, status_code=status.HTTP_201_CREATED)
async def import_exam_docx(
    file: UploadFile = File(...),
    mssv_prefix: str = Form(default=MSSV_TAG_PREFIX),
    session: Session = Depends(get_session),
) -> ExamDetailDTO:
    raw_bytes = await file.read()
    filename = file.filename or "exam.docx"

    parsed = parse_toeic_file(raw_bytes, filename=filename, mssv_prefix=mssv_prefix.strip() or MSSV_TAG_PREFIX)

    # Atomic validation rule: if ANY error exists, save NOTHING to DB!
    if parsed.errors:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "message": "Import thất bại – không có dữ liệu nào được lưu vào CSDL",
                "filename": filename,
                "errorCount": len(parsed.errors),
                "errors": parsed.errors,
            },
        )

    try:
        exam = Exam(
            name=parsed.name,
            description=f"Import từ file {filename} (MSSV tags: {mssv_prefix})",
            duration_min=parsed.duration_min,
            status="draft",
            source_filename=filename,
            created_at=utcnow(),
            updated_at=utcnow(),
        )
        session.add(exam)
        session.flush()  # get exam.id inside transaction

        passage_id_by_key: dict[str, int] = {}
        for p in parsed.passages:
            db_p = Passage(
                exam_id=exam.id,  # type: ignore[arg-type]
                part=p.part,
                title=p.title,
                content=p.content,
                order_index=p.order_index,
            )
            session.add(db_p)
            session.flush()
            passage_id_by_key[p.key] = db_p.id  # type: ignore[assignment]

        for q in parsed.questions:
            db_q = Question(
                exam_id=exam.id,  # type: ignore[arg-type]
                passage_id=passage_id_by_key.get(q.passage_key) if q.passage_key else None,
                question_no=q.no,
                part=q.part,
                question_text=q.text,
                option_a=q.options[0],
                option_b=q.options[1],
                option_c=q.options[2],
                option_d=q.options[3],
                correct_answer=q.correct,
                hint=q.hint,
                shuffle_question=q.shuffle_question,
                shuffle_options=q.shuffle_options,
            )
            session.add(db_q)

        session.commit()
        session.refresh(exam)
    except Exception as exc:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={"message": f"Lỗi khi lưu đề thi vào CSDL (đã rollback): {exc}"},
        )

    return _load_exam_detail(session, exam)


@router.get("/{exam_id}", response_model=ExamDetailDTO)
def get_exam(exam_id: int, session: Session = Depends(get_session)) -> ExamDetailDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")
    return _load_exam_detail(session, exam)


@router.put("/{exam_id}", dependencies=[Depends(get_current_active_superuser)], response_model=ExamDetailDTO)
def update_exam(
    exam_id: int,
    payload: ExamUpdatePayload,
    session: Session = Depends(get_session),
) -> ExamDetailDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")

    if payload.name is not None:
        exam.name = payload.name.strip()
    if payload.description is not None:
        exam.description = payload.description
    if payload.durationMin is not None:
        exam.duration_min = payload.durationMin

    if payload.questions:
        for q_dto in payload.questions:
            db_q = session.exec(
                select(Question).where(
                    Question.exam_id == exam_id,
                    Question.question_no == q_dto.no,
                )
            ).first()
            if not db_q:
                continue
            db_q.question_text = q_dto.text
            db_q.option_a, db_q.option_b, db_q.option_c, db_q.option_d = q_dto.options[:4]
            db_q.correct_answer = q_dto.correct
            db_q.hint = q_dto.hint
            db_q.shuffle_question = q_dto.shuffleQuestion
            db_q.shuffle_options = q_dto.shuffleOptions
            if db_q.passage_id and q_dto.passage:
                db_p = session.get(Passage, db_q.passage_id)
                if db_p:
                    db_p.content = q_dto.passage
                    if q_dto.passageTitle:
                        db_p.title = q_dto.passageTitle

    exam.updated_at = utcnow()
    session.add(exam)
    session.commit()
    session.refresh(exam)
    return _load_exam_detail(session, exam)


@router.put("/{exam_id}/questions/{question_no}", dependencies=[Depends(get_current_active_superuser)], response_model=QuestionDTO)
def update_single_question(
    exam_id: int,
    question_no: int,
    payload: QuestionUpdatePayload,
    session: Session = Depends(get_session),
) -> QuestionDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")

    db_q = session.exec(
        select(Question).where(
            Question.exam_id == exam_id,
            Question.question_no == question_no,
        )
    ).first()
    if not db_q:
        raise HTTPException(status_code=404, detail=f"Không tìm thấy câu {question_no}")

    db_q.question_text = payload.text
    db_q.option_a, db_q.option_b, db_q.option_c, db_q.option_d = payload.options
    db_q.correct_answer = payload.correct
    db_q.hint = payload.hint
    db_q.shuffle_question = payload.shuffleQuestion
    db_q.shuffle_options = payload.shuffleOptions

    passage_title = ""
    passage_content = ""
    if db_q.passage_id:
        db_p = session.get(Passage, db_q.passage_id)
        if db_p:
            if payload.passage is not None:
                db_p.content = payload.passage
            if payload.passageTitle is not None:
                db_p.title = payload.passageTitle
            session.add(db_p)
            passage_title = db_p.title
            passage_content = db_p.content

    exam.updated_at = utcnow()
    session.add(db_q)
    session.add(exam)
    session.commit()
    session.refresh(db_q)

    return QuestionDTO(
        no=db_q.question_no,
        part=db_q.part,  # type: ignore[arg-type]
        passageId=db_q.passage_id,
        passageTitle=passage_title,
        passage=passage_content,
        text=db_q.question_text,
        options=[db_q.option_a, db_q.option_b, db_q.option_c, db_q.option_d],
        correct=db_q.correct_answer,
        hint=db_q.hint or "",
        shuffleQuestion=db_q.shuffle_question,
        shuffleOptions=db_q.shuffle_options,
    )


@router.post("/{exam_id}/publish", dependencies=[Depends(get_current_active_superuser)], response_model=ExamSummaryDTO)
def publish_exam(exam_id: int, session: Session = Depends(get_session)) -> ExamSummaryDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")

    q_count = len(session.exec(select(Question.id).where(Question.exam_id == exam.id)).all())
    if q_count == 0:
        raise HTTPException(status_code=400, detail="Không thể xuất bản đề thi không có câu hỏi")

    exam.status = "published"
    exam.published_at = utcnow()
    exam.updated_at = utcnow()
    session.add(exam)
    session.commit()
    session.refresh(exam)
    return _to_summary(exam, q_count)


@router.post("/{exam_id}/unpublish", dependencies=[Depends(get_current_active_superuser)], response_model=ExamSummaryDTO)
def unpublish_exam(exam_id: int, session: Session = Depends(get_session)) -> ExamSummaryDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")
    q_count = len(session.exec(select(Question.id).where(Question.exam_id == exam.id)).all())
    exam.status = "draft"
    exam.updated_at = utcnow()
    session.add(exam)
    session.commit()
    session.refresh(exam)
    return _to_summary(exam, q_count)


@router.delete("/{exam_id}", dependencies=[Depends(get_current_active_superuser)], status_code=status.HTTP_204_NO_CONTENT)
def delete_exam(exam_id: int, session: Session = Depends(get_session)) -> None:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")
    session.delete(exam)
    session.commit()


@router.get("/{exam_id}/stats", response_model=ExamStatsDTO)
def get_exam_stats(exam_id: int, session: Session = Depends(get_session)) -> ExamStatsDTO:
    exam = session.get(Exam, exam_id)
    if not exam:
        raise HTTPException(status_code=404, detail="Không tìm thấy đề thi")

    questions = session.exec(
        select(Question).where(Question.exam_id == exam_id)
    ).all()
    q_by_no = {q.question_no: q for q in questions}
    total_q = len(questions)

    attempts = session.exec(
        select(ExamAttempt).where(ExamAttempt.exam_id == exam_id)
    ).all()
    attempt_count = len(attempts)

    if attempt_count == 0:
        return ExamStatsDTO(
            examId=str(exam.id),
            examName=exam.name,
            attempts=0,
            avg=0.0,
            avgScore495=0.0,
            totalQuestions=total_q,
            wrong=[],
        )

    avg_correct = round(sum(a.correct_count for a in attempts) / attempt_count, 1)
    avg_score495 = round(sum(a.estimated_score for a in attempts) / attempt_count, 1)

    attempt_ids = [a.id for a in attempts if a.id is not None]
    wrong_answers = session.exec(
        select(AttemptAnswer).where(
            AttemptAnswer.attempt_id.in_(attempt_ids),  # type: ignore[attr-defined]
            AttemptAnswer.is_correct == False,  # noqa: E712
        )
    ).all()

    counter = Counter(ans.question_no for ans in wrong_answers)
    top10: list[WrongQuestionStatDTO] = []
    for q_no, cnt in counter.most_common(10):
        q = q_by_no.get(q_no)
        part = q.part if q else (5 if q_no <= 130 else (6 if q_no <= 146 else 7))
        top10.append(
            WrongQuestionStatDTO(
                no=q_no,
                part=part,  # type: ignore[arg-type]
                wrongCount=cnt,
                wrongRate=round((cnt / attempt_count) * 100, 1),
            )
        )

    return ExamStatsDTO(
        examId=str(exam.id),
        examName=exam.name,
        attempts=attempt_count,
        avg=avg_correct,
        avgScore495=avg_score495,
        totalQuestions=total_q,
        wrong=top10,
    )

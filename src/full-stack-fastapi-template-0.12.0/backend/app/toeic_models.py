"""
SQLModel models & Pydantic schemas for TOEIC Reading Exam Backend.
Supports Microsoft SQL Server (mssql+pyodbc) and SQLite fallback for local dev.
"""

from datetime import datetime, timezone
from typing import List, Literal, Optional

from pydantic import BaseModel, Field as PydField
from sqlalchemy import Column, DateTime, Integer, Unicode, UnicodeText, UniqueConstraint
from sqlmodel import Field, Relationship, SQLModel


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


# ---------------------------------------------------------------------------
# Database tables (compatible with SQL Server NVARCHAR / INT / DATETIME2)
# ---------------------------------------------------------------------------

class Exam(SQLModel, table=True):
    __tablename__ = "exam"

    id: Optional[int] = Field(default=None, primary_key=True)
    name: str = Field(sa_column=Column(Unicode(255), nullable=False))
    description: Optional[str] = Field(default=None, sa_column=Column(UnicodeText, nullable=True))
    duration_min: int = Field(default=75)
    status: str = Field(default="draft", sa_column=Column(Unicode(20), nullable=False))
    source_filename: Optional[str] = Field(default=None, sa_column=Column(Unicode(255), nullable=True))
    created_at: datetime = Field(default_factory=utcnow, sa_type=DateTime(timezone=False))
    published_at: Optional[datetime] = Field(default=None, sa_type=DateTime(timezone=False))
    updated_at: datetime = Field(default_factory=utcnow, sa_type=DateTime(timezone=False))

    passages: List["Passage"] = Relationship(
        back_populates="exam",
        sa_relationship_kwargs={"cascade": "all, delete-orphan"},
    )
    questions: List["Question"] = Relationship(
        back_populates="exam",
        sa_relationship_kwargs={"cascade": "all, delete-orphan"},
    )
    attempts: List["ExamAttempt"] = Relationship(
        back_populates="exam",
        sa_relationship_kwargs={"cascade": "all, delete-orphan"},
    )


class Passage(SQLModel, table=True):
    __tablename__ = "passage"

    id: Optional[int] = Field(default=None, primary_key=True)
    exam_id: int = Field(foreign_key="exam.id", nullable=False, index=True)
    part: int = Field(sa_column=Column(Integer, nullable=False))  # 6 | 7
    title: str = Field(sa_column=Column(Unicode(500), nullable=False))
    content: str = Field(sa_column=Column(UnicodeText, nullable=False))
    image_url: Optional[str] = Field(default=None, sa_column=Column(Unicode(500), nullable=True))
    order_index: int = Field(default=0)

    exam: Optional[Exam] = Relationship(back_populates="passages")
    questions: List["Question"] = Relationship(back_populates="passage")


class Question(SQLModel, table=True):
    __tablename__ = "question"
    __table_args__ = (UniqueConstraint("exam_id", "question_no", name="uq_question_exam_no"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    exam_id: int = Field(foreign_key="exam.id", nullable=False, index=True)
    passage_id: Optional[int] = Field(default=None, foreign_key="passage.id", nullable=True)
    question_no: int = Field(nullable=False, index=True)  # 101..200
    part: int = Field(nullable=False)  # 5 | 6 | 7
    question_text: str = Field(sa_column=Column(UnicodeText, nullable=False))
    option_a: str = Field(sa_column=Column(Unicode(1000), nullable=False))
    option_b: str = Field(sa_column=Column(Unicode(1000), nullable=False))
    option_c: str = Field(sa_column=Column(Unicode(1000), nullable=False))
    option_d: str = Field(sa_column=Column(Unicode(1000), nullable=False))
    correct_answer: int = Field(nullable=False)  # 0=A, 1=B, 2=C, 3=D
    hint: Optional[str] = Field(default="", sa_column=Column(UnicodeText, nullable=True))
    shuffle_question: bool = Field(default=False)
    shuffle_options: bool = Field(default=True)

    exam: Optional[Exam] = Relationship(back_populates="questions")
    passage: Optional[Passage] = Relationship(back_populates="questions")


class ExamAttempt(SQLModel, table=True):
    __tablename__ = "exam_attempt"

    id: Optional[int] = Field(default=None, primary_key=True)
    exam_id: int = Field(foreign_key="exam.id", nullable=False, index=True)
    student_id: str = Field(sa_column=Column(Unicode(50), nullable=False))
    student_name: str = Field(default="Sinh viên", sa_column=Column(Unicode(255), nullable=False))
    started_at: datetime = Field(default_factory=utcnow, sa_type=DateTime(timezone=False))
    submitted_at: datetime = Field(default_factory=utcnow, sa_type=DateTime(timezone=False))
    duration_seconds: int = Field(default=0)
    total_questions: int = Field(default=100)
    correct_count: int = Field(default=0)
    wrong_count: int = Field(default=0)
    skipped_count: int = Field(default=0)
    estimated_score: int = Field(default=0)  # 0..495

    exam: Optional[Exam] = Relationship(back_populates="attempts")
    answers: List["AttemptAnswer"] = Relationship(
        back_populates="attempt",
        sa_relationship_kwargs={"cascade": "all, delete-orphan"},
    )


class AttemptAnswer(SQLModel, table=True):
    __tablename__ = "attempt_answer"
    __table_args__ = (UniqueConstraint("attempt_id", "question_id", name="uq_attempt_question"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    attempt_id: int = Field(foreign_key="exam_attempt.id", nullable=False, index=True)
    question_id: int = Field(foreign_key="question.id", nullable=False, index=True)
    question_no: int = Field(nullable=False)
    selected_option: Optional[int] = Field(default=None, nullable=True)  # 0..3 or None (skipped)
    is_correct: bool = Field(default=False)

    attempt: Optional[ExamAttempt] = Relationship(back_populates="answers")


# ---------------------------------------------------------------------------
# API DTOs (aligned with Frontend examStore.ts & Student Mobile App)
# ---------------------------------------------------------------------------

class QuestionDTO(BaseModel):
    no: int
    part: Literal[5, 6, 7]
    passageId: int | None = None
    passageTitle: str = ""
    passage: str = ""
    text: str
    options: list[str]
    correct: int
    hint: str = ""
    shuffleQuestion: bool = False
    shuffleOptions: bool = True


class QuestionStudentDTO(BaseModel):
    """Question payload for students. Includes correct answer only in practice mode."""
    no: int
    part: Literal[5, 6, 7]
    passageId: int | None = None
    passageTitle: str = ""
    passage: str = ""
    text: str
    options: list[str]
    correct: int | None = None
    hint: str = ""
    shuffleQuestion: bool = False
    shuffleOptions: bool = True


class CheckAnswerPayload(BaseModel):
    questionNo: int = PydField(ge=101, le=200)
    selected: int = PydField(ge=0, le=3)


class CheckAnswerResultDTO(BaseModel):
    questionNo: int
    part: Literal[5, 6, 7]
    selected: int
    correct: int
    correctLetter: str
    isCorrect: bool
    hint: str = ""


class QuestionUpdatePayload(BaseModel):
    passage: str | None = None
    passageTitle: str | None = None
    text: str
    options: list[str] = PydField(min_length=4, max_length=4)
    correct: int = PydField(ge=0, le=3)
    hint: str = ""
    shuffleQuestion: bool = False
    shuffleOptions: bool = True


class ExamSummaryDTO(BaseModel):
    id: str
    name: str
    description: str | None = None
    durationMin: int
    status: Literal["draft", "published"]
    questionCount: int
    sourceFilename: str | None = None
    createdAt: datetime
    publishedAt: datetime | None = None


class ExamDetailDTO(ExamSummaryDTO):
    questions: list[QuestionDTO]


class ExamStudentDetailDTO(BaseModel):
    id: str
    name: str
    durationMin: int
    questionCount: int
    questions: list[QuestionStudentDTO]


class ExamUpdatePayload(BaseModel):
    name: str | None = None
    description: str | None = None
    durationMin: int | None = PydField(default=None, gt=0, le=180)
    questions: list[QuestionDTO] | None = None


class WrongQuestionStatDTO(BaseModel):
    no: int
    part: Literal[5, 6, 7]
    wrongCount: int
    wrongRate: float


class ExamStatsDTO(BaseModel):
    examId: str
    examName: str
    attempts: int
    avg: float
    avgScore495: float
    totalQuestions: int
    wrong: list[WrongQuestionStatDTO]


class SubmitExamPayload(BaseModel):
    studentId: str = "2386400013"
    studentName: str = "Trần Minh Đức"
    durationSeconds: int = PydField(default=0, ge=0)
    answers: dict[str, int | None]  # {"101": 1, "102": 0, ...}


class PartBreakdownDTO(BaseModel):
    part: Literal[5, 6, 7]
    correct: int
    total: int


class AttemptQuestionReviewDTO(BaseModel):
    no: int
    part: Literal[5, 6, 7]
    selected: int | None
    correct: int
    isCorrect: bool
    hint: str = ""


class SubmitExamResultDTO(BaseModel):
    attemptId: int
    examId: str
    examName: str
    studentId: str
    studentName: str
    totalQuestions: int
    correct: int
    wrong: int
    skipped: int
    accuracy: float
    estimatedScore: int
    durationSeconds: int
    submittedAt: datetime
    byPart: list[PartBreakdownDTO]
    details: list[AttemptQuestionReviewDTO]

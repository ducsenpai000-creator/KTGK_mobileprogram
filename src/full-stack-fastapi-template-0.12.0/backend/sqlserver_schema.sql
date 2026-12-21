-- =========================================================================
-- Microsoft SQL Server Schema for TOEIC Reading Exam Application
-- MSSV: 2386400013 - Tran Minh Duc
-- Supports hierarchical structure:
--   Level 1: Part 5 (standalone questions: passage_id IS NULL)
--   Level 2: Part 6 & Part 7 (passages -> dependent questions)
-- =========================================================================

IF DB_ID(N'TOEIC_Reading_DB') IS NULL
BEGIN
    CREATE DATABASE TOEIC_Reading_DB;
END
GO

USE TOEIC_Reading_DB;
GO

-- 1. Exams (De thi)
IF OBJECT_ID(N'dbo.exam', N'U') IS NULL
CREATE TABLE dbo.exam (
    id              INT IDENTITY(1,1) PRIMARY KEY,
    name            NVARCHAR(255) NOT NULL,
    description     NVARCHAR(MAX) NULL,
    duration_min    INT NOT NULL DEFAULT 75 CHECK (duration_min > 0),
    status          NVARCHAR(20) NOT NULL DEFAULT N'draft'
                        CHECK (status IN (N'draft', N'published')),
    source_filename NVARCHAR(255) NULL,
    created_at      DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    published_at    DATETIME2 NULL,
    updated_at      DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- 2. Passages (Bai doc / hinh anh cho Part 6 & Part 7)
IF OBJECT_ID(N'dbo.passage', N'U') IS NULL
CREATE TABLE dbo.passage (
    id          INT IDENTITY(1,1) PRIMARY KEY,
    exam_id     INT NOT NULL,
    part        TINYINT NOT NULL CHECK (part IN (6, 7)),
    title       NVARCHAR(500) NOT NULL,
    content     NVARCHAR(MAX) NOT NULL,
    image_url   NVARCHAR(500) NULL,
    order_index INT NOT NULL DEFAULT 0,
    CONSTRAINT FK_passage_exam
        FOREIGN KEY (exam_id) REFERENCES dbo.exam(id) ON DELETE CASCADE
);
GO

CREATE INDEX IX_passage_exam_part ON dbo.passage(exam_id, part);
GO

-- 3. Questions (Cau hoi 101-200)
IF OBJECT_ID(N'dbo.question', N'U') IS NULL
CREATE TABLE dbo.question (
    id               INT IDENTITY(1,1) PRIMARY KEY,
    exam_id          INT NOT NULL,
    passage_id       INT NULL,  -- NULL cho Part 5 (Level 1)
    question_no      INT NOT NULL CHECK (question_no BETWEEN 101 AND 200),
    part             TINYINT NOT NULL CHECK (part IN (5, 6, 7)),
    question_text    NVARCHAR(MAX) NOT NULL,
    option_a         NVARCHAR(1000) NOT NULL,
    option_b         NVARCHAR(1000) NOT NULL,
    option_c         NVARCHAR(1000) NOT NULL,
    option_d         NVARCHAR(1000) NOT NULL,
    correct_answer   TINYINT NOT NULL CHECK (correct_answer BETWEEN 0 AND 3), -- 0=A,1=B,2=C,3=D
    hint             NVARCHAR(MAX) NULL,
    shuffle_question BIT NOT NULL DEFAULT 0, -- Tag [MSSV_SHUFFLE_Q]
    shuffle_options  BIT NOT NULL DEFAULT 1, -- Tag [MSSV_SHUFFLE_A]
    CONSTRAINT UQ_question_exam_no UNIQUE (exam_id, question_no),
    CONSTRAINT FK_question_exam
        FOREIGN KEY (exam_id) REFERENCES dbo.exam(id) ON DELETE CASCADE,
    CONSTRAINT FK_question_passage
        FOREIGN KEY (passage_id) REFERENCES dbo.passage(id) ON DELETE NO ACTION
);
GO

CREATE INDEX IX_question_exam_part ON dbo.question(exam_id, part, question_no);
GO

-- 4. Exam Attempts (Luot lam bai cua sinh vien)
IF OBJECT_ID(N'dbo.exam_attempt', N'U') IS NULL
CREATE TABLE dbo.exam_attempt (
    id               INT IDENTITY(1,1) PRIMARY KEY,
    exam_id          INT NOT NULL,
    student_id       NVARCHAR(50) NOT NULL,
    student_name     NVARCHAR(255) NOT NULL DEFAULT N'Sinh viên',
    started_at       DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    submitted_at     DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    duration_seconds INT NOT NULL DEFAULT 0,
    total_questions  INT NOT NULL DEFAULT 100,
    correct_count    INT NOT NULL DEFAULT 0,
    wrong_count      INT NOT NULL DEFAULT 0,
    skipped_count    INT NOT NULL DEFAULT 0,
    estimated_score  INT NOT NULL DEFAULT 0 CHECK (estimated_score BETWEEN 0 AND 495),
    CONSTRAINT FK_attempt_exam
        FOREIGN KEY (exam_id) REFERENCES dbo.exam(id) ON DELETE CASCADE
);
GO

CREATE INDEX IX_attempt_exam ON dbo.exam_attempt(exam_id, submitted_at DESC);
GO

-- 5. Attempt Answers (Chi tiet dap an tung cau trong luot thi)
IF OBJECT_ID(N'dbo.attempt_answer', N'U') IS NULL
CREATE TABLE dbo.attempt_answer (
    id              INT IDENTITY(1,1) PRIMARY KEY,
    attempt_id      INT NOT NULL,
    question_id     INT NOT NULL,
    question_no     INT NOT NULL,
    selected_option TINYINT NULL CHECK (selected_option IS NULL OR selected_option BETWEEN 0 AND 3),
    is_correct      BIT NOT NULL DEFAULT 0,
    CONSTRAINT UQ_attempt_question UNIQUE (attempt_id, question_id),
    CONSTRAINT FK_answer_attempt
        FOREIGN KEY (attempt_id) REFERENCES dbo.exam_attempt(id) ON DELETE CASCADE,
    CONSTRAINT FK_answer_question
        FOREIGN KEY (question_id) REFERENCES dbo.question(id) ON DELETE NO ACTION
);
GO

CREATE INDEX IX_answer_question_correct ON dbo.attempt_answer(question_id, is_correct);
GO

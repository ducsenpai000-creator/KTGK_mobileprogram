"""
Strict .docx parser and validator for TOEIC Reading exams.

Tag format (MSSV prefix, default 2386400013):
  [2386400013_EXAM]      Ten de thi
  [2386400013_DURATION]  Thoi gian lam bai (phut)
  [2386400013_PART]      5 | 6 | 7
  [2386400013_PASSAGE]   Tieu de nhom / bai doc (Part 6 & 7)
  [/2386400013_PASSAGE]  Ket thuc bai doc
  [2386400013_Q]         So thu tu + noi dung cau hoi (VD: 101. Ms. ...)
  [2386400013_A]         Dap an A
  [2386400013_B]         Dap an B
  [2386400013_C]         Dap an C
  [2386400013_D]         Dap an D
  [2386400013_ANS]       A | B | C | D
  [2386400013_HINT]      Goi y cau tra loi
  [2386400013_SHUFFLE_Q] TRUE | FALSE (hoac 1 | 0)
  [2386400013_SHUFFLE_A] TRUE | FALSE (hoac 1 | 0)

Atomic validation guarantee:
  If ANY validation error is found, the caller MUST abort and save NOTHING to DB.
"""

from __future__ import annotations

import io
import re
import unicodedata
from dataclasses import dataclass, field

from docx import Document

LETTER_TO_INDEX = {"A": 0, "B": 1, "C": 2, "D": 3}


@dataclass
class ParsedPassage:
    key: str
    part: int
    title: str
    content: str
    order_index: int


@dataclass
class ParsedQuestion:
    no: int
    part: int
    passage_key: str | None
    text: str
    options: list[str]
    correct: int
    hint: str
    shuffle_question: bool
    shuffle_options: bool


@dataclass
class ParsedExam:
    name: str
    duration_min: int
    passages: list[ParsedPassage] = field(default_factory=list)
    questions: list[ParsedQuestion] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)


def _parse_bool(val: str) -> bool | None:
    v = val.strip().upper()
    if v in ("TRUE", "1", "YES", "CO"):
        return True
    if v in ("FALSE", "0", "NO", "KHONG"):
        return False
    return None


def parse_toeic_file(
    file_bytes: bytes,
    filename: str = "exam.docx",
    mssv_prefix: str = "2386400013",
) -> ParsedExam:
    """Đọc file đề thi có thẻ: hỗ trợ cả Word (.docx) và PDF (.pdf)."""
    name = (filename or "").lower()
    if name.endswith(".docx"):
        return parse_toeic_docx(file_bytes, filename=filename, mssv_prefix=mssv_prefix)
    if name.endswith(".pdf"):
        return parse_toeic_pdf(file_bytes, filename=filename, mssv_prefix=mssv_prefix)
    result = ParsedExam(name="", duration_min=75)
    result.errors.append("File phải có định dạng .docx (Word) hoặc .pdf")
    return result


def parse_toeic_docx(
    file_bytes: bytes,
    filename: str = "exam.docx",
    mssv_prefix: str = "2386400013",
) -> ParsedExam:
    """Parse and strictly validate a tagged TOEIC Reading .docx file."""
    result = ParsedExam(name="", duration_min=75)

    if not filename.lower().endswith(".docx"):
        result.errors.append("File phải có định dạng .docx")
        return result

    try:
        doc = Document(io.BytesIO(file_bytes))
    except Exception as exc:
        result.errors.append(f"Không thể đọc file Word (.docx): {exc}")
        return result

    return parse_toeic_lines([p.text.strip() for p in doc.paragraphs], mssv_prefix)


def pdf_to_lines(file_bytes: bytes, mssv_prefix: str) -> list[str]:
    """Trích văn bản PDF thành các 'đoạn' giống đoạn Word: mỗi thẻ bắt đầu một đoạn,
    dòng bị ngắt do xuống dòng được nối lại; nội dung bài đọc (giữa thẻ PASSAGE và /PASSAGE)
    giữ theo từng khối văn bản."""
    import pymupdf  # import muộn: chỉ cần khi đọc PDF

    start_re = re.compile(rf"^\[/?{mssv_prefix}_[A-Z0-9_]+\]")
    paras: list[str] = []
    cur: str | None = None
    in_passage = False

    with pymupdf.open(stream=file_bytes, filetype="pdf") as doc:
        for page in doc:
            for block in page.get_text("blocks", sort=True):
                if block[6] != 0:  # bỏ khối ảnh
                    continue
                # Bỏ số trang: khối chỉ gồm 1–3 chữ số nằm sát mép trên/dưới trang
                if re.fullmatch(r"\d{1,3}", block[4].strip()) and (
                    block[3] < page.rect.height * 0.08 or block[1] > page.rect.height * 0.92
                ):
                    continue
                first_in_block = True
                for raw in block[4].splitlines():
                    # NFKC: gộp ký tự ghép của PDF (ﬁ → fi, ﬀ → ff), nbsp → khoảng trắng, chuẩn hóa dấu tiếng Việt
                    ln = unicodedata.normalize("NFKC", raw).strip()
                    if not ln:
                        continue
                    if start_re.match(ln):
                        if cur is not None:
                            paras.append(cur)
                        cur = ln
                        if ln.startswith(f"[{mssv_prefix}_PASSAGE]"):
                            in_passage = True
                        elif ln.startswith(f"[/{mssv_prefix}_PASSAGE]"):
                            in_passage = False
                    else:
                        start_new = (
                            cur is None
                            or cur.startswith("[/")  # sau thẻ đóng luôn là đoạn mới
                            or (first_in_block and in_passage)  # khối mới trong bài đọc
                        )
                        if start_new:
                            if cur is not None:
                                paras.append(cur)
                            cur = ln
                        elif cur.endswith("-") and ln[:1].islower() and len(cur) > 1 and cur[-2].isalpha():
                            cur += ln  # ngắt dòng ngay sau dấu gạch nối (high-|quality): nối liền
                        else:
                            cur += " " + ln  # dòng bị ngắt: nối vào đoạn trước
                    first_in_block = False
        if cur is not None:
            paras.append(cur)
    return paras


def parse_toeic_pdf(
    file_bytes: bytes,
    filename: str = "exam.pdf",
    mssv_prefix: str = "2386400013",
) -> ParsedExam:
    """Đọc và kiểm tra chặt file PDF đề thi có thẻ (cùng bộ thẻ và cùng quy tắc như file Word)."""
    result = ParsedExam(name="", duration_min=75)
    try:
        lines = pdf_to_lines(file_bytes, mssv_prefix)
    except Exception as exc:
        result.errors.append(f"Không thể đọc file PDF: {exc}")
        return result
    if not any(ln.startswith(f"[{mssv_prefix}_") for ln in lines):
        result.errors.append(
            "PDF không có văn bản chứa thẻ [" + mssv_prefix + "_…] (có thể là PDF quét ảnh, "
            "chưa hỗ trợ OCR). Hãy xuất PDF từ file Word có thẻ, hoặc import trực tiếp file Word."
        )
        return result
    return parse_toeic_lines(lines, mssv_prefix)


def parse_toeic_lines(lines: list[str], mssv_prefix: str) -> ParsedExam:
    """Phân tích danh sách dòng/đoạn có thẻ (dùng chung cho Word và PDF)."""
    result = ParsedExam(name="", duration_min=75)

    tag_re = re.compile(rf"^\[({mssv_prefix}_[A-Z0-9_]+)\]\s*(.*)$")
    close_passage_tag = f"[/{mssv_prefix}_PASSAGE]"

    current_part: int | None = None
    in_passage = False
    current_passage_title = ""
    current_passage_lines: list[str] = []
    active_passage_key: str | None = None
    passage_counter = 0

    current_q: dict | None = None

    def flush_question() -> None:
        nonlocal current_q
        if current_q is None:
            return
        q_no = current_q.get("no")
        label = f"Câu {q_no}" if q_no is not None else "Câu hỏi"

        if q_no is None:
            result.errors.append(f"{label}: thiếu số thứ tự câu hỏi hợp lệ (101–200)")
        elif not (101 <= q_no <= 200):
            result.errors.append(f"{label}: số thứ tự ngoài phạm vi TOEIC Reading (101–200)")

        part = current_q.get("part")
        if part not in (5, 6, 7):
            result.errors.append(f"{label}: thiếu hoặc sai thẻ [{mssv_prefix}_PART] (chỉ chấp nhận 5, 6, 7)")
            part = 5

        if part in (6, 7) and not current_q.get("passage_key"):
            result.errors.append(f"{label} (Part {part}): thiếu thẻ bài đọc [{mssv_prefix}_PASSAGE]")

        q_text = current_q.get("text", "").strip()
        if not q_text:
            result.errors.append(f"{label}: thiếu nội dung câu hỏi [{mssv_prefix}_Q]")

        opts: list[str] = []
        missing_opts: list[str] = []
        for letter in ("A", "B", "C", "D"):
            val = current_q.get(f"opt_{letter}")
            if val is None or not str(val).strip():
                missing_opts.append(letter)
                opts.append("")
            else:
                opts.append(str(val).strip())
        if missing_opts:
            result.errors.append(
                f"{label}: thiếu đáp án {', '.join(missing_opts)} (thiếu thẻ [{mssv_prefix}_{'/'.join(missing_opts)}])"
            )

        ans_raw = current_q.get("ans")
        correct_idx = -1
        if ans_raw is None or not str(ans_raw).strip():
            result.errors.append(f"{label}: thiếu thẻ đáp án đúng [{mssv_prefix}_ANS]")
        else:
            key = str(ans_raw).strip().upper()[:1]
            if key not in LETTER_TO_INDEX:
                result.errors.append(f"{label}: giá trị [{mssv_prefix}_ANS] không hợp lệ ('{ans_raw}'), chỉ chấp nhận A/B/C/D")
            else:
                correct_idx = LETTER_TO_INDEX[key]

        hint_val = current_q.get("hint")
        if hint_val is None or not str(hint_val).strip():
            result.errors.append(f"{label}: thiếu thẻ gợi ý [{mssv_prefix}_HINT]")

        sq_raw = current_q.get("shuffle_q")
        sq_bool = _parse_bool(sq_raw) if sq_raw is not None else None
        if sq_bool is None:
            result.errors.append(f"{label}: thiếu hoặc sai thẻ hoán vị câu hỏi [{mssv_prefix}_SHUFFLE_Q] (TRUE/FALSE)")
            sq_bool = False

        sa_raw = current_q.get("shuffle_a")
        sa_bool = _parse_bool(sa_raw) if sa_raw is not None else None
        if sa_bool is None:
            result.errors.append(f"{label}: thiếu hoặc sai thẻ hoán vị đáp án [{mssv_prefix}_SHUFFLE_A] (TRUE/FALSE)")
            sa_bool = True

        result.questions.append(
            ParsedQuestion(
                no=q_no if q_no is not None else -1,
                part=part,
                passage_key=current_q.get("passage_key") if part in (6, 7) else None,
                text=q_text,
                options=opts,
                correct=max(0, correct_idx),
                hint=(hint_val or "").strip(),
                shuffle_question=sq_bool,
                shuffle_options=sa_bool,
            )
        )
        current_q = None

    for line_idx, raw_line in enumerate(lines, start=1):
        if not raw_line:
            continue

        if raw_line == close_passage_tag:
            if not in_passage:
                result.errors.append(f"Dòng {line_idx}: gặp thẻ đóng {close_passage_tag} nhưng không có thẻ mở")
                continue
            passage_counter += 1
            pkey = f"P{current_part}_{passage_counter}"
            content = "\n".join(current_passage_lines).strip()
            if not content:
                result.errors.append(f"Bài đọc #{passage_counter} ({current_passage_title}): nội dung rỗng")
            result.passages.append(
                ParsedPassage(
                    key=pkey,
                    part=current_part if current_part in (6, 7) else 7,
                    title=current_passage_title or f"Passage {passage_counter}",
                    content=content,
                    order_index=passage_counter,
                )
            )
            active_passage_key = pkey
            in_passage = False
            current_passage_title = ""
            current_passage_lines = []
            continue

        if in_passage:
            # Guard against unclosed passage running into a question tag
            if tag_re.match(raw_line):
                result.errors.append(
                    f"Dòng {line_idx}: bài đọc '{current_passage_title}' chưa có thẻ đóng {close_passage_tag}"
                )
                in_passage = False
            else:
                current_passage_lines.append(raw_line)
                continue

        m = tag_re.match(raw_line)
        if not m:
            continue

        tag, value = m.group(1), m.group(2).strip()
        suffix = tag[len(mssv_prefix) + 1 :]

        if suffix == "EXAM":
            result.name = value
        elif suffix == "DURATION":
            try:
                dur = int(value)
                if dur <= 0:
                    raise ValueError("duration must be positive")
                result.duration_min = dur
            except ValueError:
                result.errors.append(f"Dòng {line_idx}: thẻ [{tag}] phải là số phút nguyên dương (nhận '{value}')")
        elif suffix == "PART":
            flush_question()
            try:
                p_num = int(value)
                if p_num not in (5, 6, 7):
                    raise ValueError("part must be 5, 6, or 7")
                current_part = p_num
                if p_num == 5:
                    active_passage_key = None
            except ValueError:
                result.errors.append(f"Dòng {line_idx}: thẻ [{tag}] không hợp lệ ('{value}'), chỉ chấp nhận 5, 6, 7")
        elif suffix == "PASSAGE":
            flush_question()
            in_passage = True
            current_passage_title = value
            current_passage_lines = []
        elif suffix == "Q":
            flush_question()
            qm = re.match(r"^(\d+)\s*[.):]?\s*(.*)$", value)
            if not qm:
                result.errors.append(f"Dòng {line_idx}: thẻ [{tag}] thiếu số thứ tự câu hỏi ('{value}')")
                current_q = {"no": None, "part": current_part, "passage_key": active_passage_key, "text": value}
            else:
                current_q = {
                    "no": int(qm.group(1)),
                    "part": current_part,
                    "passage_key": active_passage_key,
                    "text": qm.group(2).strip(),
                }
        elif suffix in ("A", "B", "C", "D"):
            if current_q is None:
                result.errors.append(f"Dòng {line_idx}: gặp đáp án [{tag}] nhưng chưa có thẻ [{mssv_prefix}_Q]")
            else:
                current_q[f"opt_{suffix}"] = value
        elif suffix == "ANS":
            if current_q is None:
                result.errors.append(f"Dòng {line_idx}: gặp [{tag}] nhưng chưa có thẻ [{mssv_prefix}_Q]")
            else:
                current_q["ans"] = value
        elif suffix == "HINT":
            if current_q is None:
                result.errors.append(f"Dòng {line_idx}: gặp [{tag}] nhưng chưa có thẻ [{mssv_prefix}_Q]")
            else:
                current_q["hint"] = value
        elif suffix == "SHUFFLE_Q":
            if current_q is None:
                result.errors.append(f"Dòng {line_idx}: gặp [{tag}] nhưng chưa có thẻ [{mssv_prefix}_Q]")
            else:
                current_q["shuffle_q"] = value
        elif suffix == "SHUFFLE_A":
            if current_q is None:
                result.errors.append(f"Dòng {line_idx}: gặp [{tag}] nhưng chưa có thẻ [{mssv_prefix}_Q]")
            else:
                current_q["shuffle_a"] = value
        else:
            result.errors.append(f"Dòng {line_idx}: thẻ không được hỗ trợ [{tag}]")

    if in_passage:
        result.errors.append(f"Bài đọc '{current_passage_title}' chưa được đóng bằng thẻ {close_passage_tag}")

    flush_question()

    # Global checks
    if not result.name:
        result.errors.append(f"Thiếu thẻ tên đề thi [{mssv_prefix}_EXAM]")
    if not result.questions:
        result.errors.append(f"Không tìm thấy câu hỏi nào có định dạng thẻ [{mssv_prefix}_Q]")
        return result

    # Sequence & duplicate checks
    seen: set[int] = set()
    expected_no = 101
    for q in result.questions:
        if q.no == -1:
            continue
        if q.no in seen:
            result.errors.append(f"Câu {q.no}: bị trùng lặp số thứ tự trong file")
        seen.add(q.no)
        if q.no != expected_no:
            result.errors.append(f"Sai số thứ tự câu hỏi: cần câu {expected_no}, tìm thấy câu {q.no}")
            expected_no = q.no + 1
        else:
            expected_no += 1

    # Deduplicate errors while preserving order
    result.errors = list(dict.fromkeys(result.errors))
    return result

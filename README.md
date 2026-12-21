# TOEIC Reading – Bài kiểm tra giữa kỳ (Lập trình trên thiết bị di động)

Sinh viên: **Trần Minh Đức – 2386400013 – lớp 23DKHA1** (Nhóm 6).

Hệ thống thi TOEIC Reading (câu 101–200, 75 phút):
- **Web giảng viên** – từ source *full-stack-fastapi-template 0.12.0* (FastAPI + React) + **Microsoft SQL Server**: import đề từ Word/PDF (thẻ `[2386400013_…]`), xem trước/sửa, xuất bản/đóng ca thi, thống kê (số lượt thi, điểm trung bình, top 10 câu sai nhiều nhất).
- **App sinh viên** – Flutter, chạy trên máy ảo Android (Genymotion): danh sách đề, làm bài có đồng hồ 75 phút, nộp bài, xem kết quả đúng/sai/bỏ qua.

## Link thiết kế
- Giao diện Giảng viên (web) – Figma: https://www.figma.com/design/bLivCltz18vMZxHHLnLbL1/Untitled
- Giao diện Sinh viên (mobile) – Figma: _(bổ sung)_

## Cấu trúc
| Thư mục | Nội dung |
|---|---|
| `src/full-stack-fastapi-template-0.12.0/backend` | Backend FastAPI (entry `app/main.py`), API giảng viên `app/api/routes/exams.py`, API sinh viên `student.py`, parser Word `app/services/docx_parser.py`, SQL tạo bảng `sqlserver_schema.sql` |
| `src/full-stack-fastapi-template-0.12.0/frontend` | Web giảng viên (React + Vite). Bản demo tĩnh dùng dữ liệu giả: build với `VITE_DEMO=1` |
| `src/student_app` | App sinh viên Flutter |
| `TOEIC_Reading_v05_2386400013.docx` | Đề thi Word có gắn thẻ (100 câu) |
| `TOEIC_Reading_v05_LOI_demo.docx` | Đề cố ý sai định dạng để demo báo lỗi khi import |
| `design/` | Bản mockup HTML và prompt thiết kế (bản thiết kế chính nằm trên Figma, xem link ở trên) |
| `report_assets/` | Ảnh dùng trong báo cáo |
| `BaoCao-TranMinhDuc-2386400013.docx` | Báo cáo |

## Cách chạy
**1. SQL Server** (Express, đăng nhập Windows). Tạo CSDL `TOEIC_Reading_DB` bằng `backend/sqlserver_schema.sql` (hoặc để backend tự tạo bảng khi khởi động).

**2. Backend** (Python ≥ 3.14, thư viện cần ODBC Driver 17 for SQL Server):
```powershell
cd src/full-stack-fastapi-template-0.12.0/backend
copy .env.example .env            # chỉnh DATABASE_URL nếu cần
cd ..                             # file .env gốc (template): đặt DATABASE_URL giống trên, SECRET_KEY, FIRST_SUPERUSER, FIRST_SUPERUSER_PASSWORD, PROJECT_NAME
cd backend
uv sync                           # tạo .venv (Python 3.14) và cài thư viện, gồm pyodbc
.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```
Khi khởi động, backend tạo bảng, tài khoản quản trị (`FIRST_SUPERUSER`) và tài khoản **khách chỉ xem** `khach@demo.edu.vn` / `khach12345`.
Tài liệu API: http://localhost:8000/docs

**3. Web giảng viên**
```powershell
cd src/full-stack-fastapi-template-0.12.0/frontend
npm install
npm run dev          # http://localhost:5173 (proxy /api -> :8000)
npm run build        # xuất ra backend/app/frontend để backend phục vụ luôn ở http://localhost:8000
```
Đăng nhập bằng tài khoản quản trị, hoặc nút "Vào bằng tài khoản khách (chỉ xem)".

**4. App sinh viên (Flutter)**
```powershell
cd src/student_app
flutter pub get
flutter build apk --debug --target-platform android-x64
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```
Từ máy ảo Genymotion, máy chủ được gọi qua `http://10.0.3.2:8000/api/v1` (đổi được trong màn cấu hình server của app).

## Ghi chú
- API sinh viên không bao giờ trả đáp án đúng khi đang làm bài; endpoint `/student/exams/{id}/check` đã tắt (HTTP 410), app không còn nút kiểm tra đáp án giữa chừng. Kết quả chỉ có sau khi nộp.
- Hoán vị: app xáo câu Part 5 (SHUFFLE_Q) và cả nhóm bài đọc Part 6/7, xáo thứ tự đáp án (SHUFFLE_A); chấm điểm luôn theo đáp án gốc.
- Import chấp nhận cả `.docx` và `.pdf` (PDF phải có lớp chữ, không hỗ trợ PDF quét ảnh).
- Không đẩy các file `.env`; dùng `.env.example` làm mẫu.

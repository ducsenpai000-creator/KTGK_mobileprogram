// BẢN DEMO (chỉ dùng khi build với VITE_DEMO=1): giả lập backend ngay trong trình duyệt
// để đăng giao diện giảng viên thành 1 trang tĩnh, ai mở link cũng dùng thử được.
// Dữ liệu đề lấy từ CSDL thật (exam1.json); mọi thao tác chỉ nằm trong bộ nhớ trang, tải lại là reset.
import exam1 from "./exam1.json"

type Q = {
  no: number
  part: number
  passageId: number | null
  passageTitle: string
  passage: string
  text: string
  options: string[]
  correct: number
  hint: string
  shuffleQuestion: boolean
  shuffleOptions: boolean
}
type Exam = {
  id: string
  name: string
  description: string | null
  durationMin: number
  status: "draft" | "published"
  questionCount: number
  sourceFilename: string | null
  createdAt: string
  publishedAt: string | null
  questions: Q[]
}

let seq = 1
const exams: Exam[] = [structuredClone(exam1) as unknown as Exam]

const summary = (e: Exam) => {
  const { questions: _q, ...rest } = e
  return { ...rest, questionCount: e.questions.length }
}

const json = (body: unknown, status = 200) =>
  new Response(status === 204 ? null : JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  })

// Thống kê MẪU để minh họa màn hình thống kê (trong demo chưa có sinh viên thật làm bài).
function fakeStats(e: Exam) {
  const attempts = e.status === "published" ? 12 : 0
  const picks = [118, 127, 133, 141, 149, 152, 160, 171, 176, 188]
  const wrong = picks
    .map((no, i) => {
      const q = e.questions.find((x) => x.no === no) ?? e.questions[i]
      const wrongCount = Math.max(1, Math.round(attempts * (0.75 - i * 0.05)))
      return {
        no: q?.no ?? no,
        part: q?.part ?? 5,
        wrongCount: attempts ? wrongCount : 0,
        wrongRate: attempts ? Math.round((wrongCount / attempts) * 100) : 0,
      }
    })
    .filter(() => attempts > 0)
  return {
    examId: e.id,
    examName: e.name,
    attempts,
    avg: attempts ? 61.4 : 0,
    avgScore495: attempts ? 318 : 0,
    totalQuestions: e.questions.length,
    wrong,
  }
}

async function handle(url: URL, init?: RequestInit): Promise<Response> {
  const method = (init?.method ?? "GET").toUpperCase()
  const path = url.pathname.replace(/^.*\/api\/v1/, "")
  const m = path.match(/^\/exams(?:\/(\d+))?(?:\/(publish|unpublish|stats|questions\/(\d+)))?$/)
  if (path === "/exams/import" && method === "POST") {
    const file = (init?.body as FormData).get("file") as File
    if (!/\.(docx|pdf)$/i.test(file.name)) {
      return json({ detail: { message: "Chỉ nhận file .docx hoặc .pdf", errors: [] } }, 400)
    }
    if (/loi|error|sai/i.test(file.name)) {
      return json(
        {
          detail: {
            message: "File Word sai định dạng, không lưu gì vào CSDL",
            errors: [
              "Câu 103: thiếu thẻ đáp án đúng [2386400013_ANS]",
              "Câu 111: chỉ có 3 phương án, cần đủ A, B, C, D",
              "Câu 125: thẻ [2386400013_Q] xuất hiện 2 lần liên tiếp",
              "Câu 147: thuộc Part 7 nhưng không có đoạn văn [2386400013_PASSAGE]",
            ],
          },
        },
        400,
      )
    }
    seq += 1
    const copy = structuredClone(exam1) as unknown as Exam
    Object.assign(copy, {
      id: String(100 + seq),
      name: file.name.replace(/\.(docx|pdf)$/i, ""),
      status: "draft",
      sourceFilename: file.name,
      publishedAt: null,
      createdAt: new Date().toISOString(),
    })
    exams.push(copy)
    return json(copy)
  }
  if (!m) return json({ detail: "Không có trong bản demo" }, 404)
  const [, id, sub, qno] = m
  if (!id) return json(exams.map(summary))
  const e = exams.find((x) => x.id === id)
  if (!e) return json({ detail: "Không tìm thấy đề" }, 404)
  if (sub === "stats") return json(fakeStats(e))
  if (sub === "publish" || sub === "unpublish") {
    e.status = sub === "publish" ? "published" : "draft"
    e.publishedAt = sub === "publish" ? new Date().toISOString() : null
    return json(summary(e))
  }
  if (qno) {
    const q = e.questions.find((x) => x.no === Number(qno))
    if (!q) return json({ detail: "Không có câu này" }, 404)
    Object.assign(q, JSON.parse(String(init?.body)))
    return json(q)
  }
  if (method === "DELETE") {
    exams.splice(exams.indexOf(e), 1)
    return json(null, 204)
  }
  if (method === "PUT") {
    Object.assign(e, JSON.parse(String(init?.body)))
    return json(e)
  }
  return json(e)
}

export function installDemo(axiosInstance: {
  defaults: { adapter?: unknown }
}) {
  localStorage.setItem("access_token", "demo")
  const realFetch = window.fetch.bind(window)
  window.fetch = (input, init) => {
    const url = new URL(
      typeof input === "string" ? input : input instanceof URL ? input.href : input.url,
      window.location.href,
    )
    if (url.pathname.includes("/api/v1/")) return handle(url, init)
    return realFetch(input, init)
  }
  // Thanh bên gọi /users/me qua axios
  axiosInstance.defaults.adapter = async (config: { url?: string }) => ({
    data: {
      id: "demo",
      email: "khach@demo.edu.vn",
      full_name: "Khách (giảng viên)",
      is_active: true,
      is_superuser: true,
    },
    status: 200,
    statusText: "OK",
    headers: {},
    config,
  })
}

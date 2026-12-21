import { createFileRoute, Link } from "@tanstack/react-router"
import { Check } from "lucide-react"
import { useEffect, useState } from "react"

import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import useCustomToast from "@/hooks/useCustomToast"
import {
  type Question,
  useExam,
  usePublishExam,
  useSaveQuestion,
  useUnpublishExam,
  useUpdateExam,
} from "@/lib/examApi"
import { cn } from "@/lib/utils"

export const Route = createFileRoute("/_layout/exams/$examId")({
  component: ExamPreview,
  head: () => ({ meta: [{ title: "Xem trước đề - TOEIC Reading" }] }),
})

const PARTS: { part: 5 | 6 | 7; range: string }[] = [
  { part: 5, range: "101–130" },
  { part: 6, range: "131–146" },
  { part: 7, range: "147–200" },
]

const textareaClass =
  "border-input w-full rounded-xl border bg-transparent px-3 py-2 text-sm shadow-xs outline-none focus-visible:border-ring focus-visible:ring-ring/50 focus-visible:ring-[3px]"

function ExamPreview() {
  const { examId } = Route.useParams()
  const { data: exam, isLoading, error } = useExam(examId)
  const publish = usePublishExam()
  const unpublish = useUnpublishExam()
  const save = useSaveQuestion(examId)
  const updateExam = useUpdateExam(examId)
  const [meta, setMeta] = useState<{
    name: string
    durationMin: number
  } | null>(null)
  const { showSuccessToast, showErrorToast } = useCustomToast()
  const [currentNo, setCurrentNo] = useState(101)
  const [draft, setDraft] = useState<Question | null>(null)

  const current = exam?.questions.find((x) => x.no === currentNo)
  const first = exam?.questions[0]
  // Nạp bản nháp khi đổi câu hoặc dữ liệu từ server thay đổi
  // biome-ignore lint/correctness/useExhaustiveDependencies: chỉ reset khi `current` đổi
  useEffect(() => {
    if (current) setDraft({ ...current, options: [...current.options] })
    else if (first) setCurrentNo(first.no)
  }, [current, first])

  // biome-ignore lint/correctness/useExhaustiveDependencies: chỉ nạp khi dữ liệu đề đổi
  useEffect(() => {
    if (exam) setMeta({ name: exam.name, durationMin: exam.durationMin })
  }, [exam?.name, exam?.durationMin])

  if (isLoading) return <p className="text-muted-foreground">Đang tải…</p>
  if (error || !exam) {
    return (
      <p className="text-muted-foreground">
        Không tìm thấy đề.{" "}
        <Link to="/exams" className="underline">
          Quay lại danh sách
        </Link>
      </p>
    )
  }

  const dirty =
    !!draft && !!current && JSON.stringify(draft) !== JSON.stringify(current)
  const set = (patch: Partial<Question>) =>
    setDraft((d) => (d ? { ...d, ...patch } : d))
  const idx = exam.questions.findIndex((x) => x.no === currentNo)
  // Hỏi lại khi rời câu đang có thay đổi chưa lưu
  const gotoQuestion = (no: number) => {
    if (no === currentNo) return
    if (
      dirty &&
      !window.confirm(
        "Câu này có thay đổi chưa lưu. Bỏ thay đổi và chuyển câu?",
      )
    )
      return
    setCurrentNo(no)
  }
  const go = (delta: number) => {
    const next = exam.questions[idx + delta]
    if (next) gotoQuestion(next.no)
  }
  const metaDirty =
    !!meta && (meta.name !== exam.name || meta.durationMin !== exam.durationMin)

  return (
    <div className="flex flex-col gap-5">
      <div className="rounded-3xl bg-gradient-to-br from-blue-800 to-blue-600 p-5 text-white shadow-lg">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <Link to="/exams" className="text-xs text-blue-100 hover:underline">
              ‹ Danh sách đề
            </Link>
            <h1 className="text-xl font-bold">{exam.name}</h1>
            <p className="text-xs text-blue-100">
              {exam.status === "published" ? "Đã xuất bản" : "Nháp"} •{" "}
              {exam.durationMin} phút • {exam.questionCount} câu
            </p>
          </div>
          {exam.status === "draft" ? (
            <Button
              className="rounded-full bg-green-500 hover:bg-green-600"
              disabled={publish.isPending}
              onClick={() =>
                publish.mutate(exam.id, {
                  onSuccess: () => showSuccessToast("Đã xuất bản đề thi"),
                  onError: (e) => showErrorToast(e.message),
                })
              }
            >
              Xuất bản đề
            </Button>
          ) : (
            <Button
              className="rounded-full bg-white/20 hover:bg-white/30"
              disabled={unpublish.isPending}
              onClick={() =>
                unpublish.mutate(exam.id, {
                  onSuccess: () => showSuccessToast("Đã đóng ca thi"),
                  onError: (e) => showErrorToast(e.message),
                })
              }
            >
              Đóng ca thi
            </Button>
          )}
        </div>
        {meta && (
          <div className="mt-4 flex flex-wrap items-end gap-3">
            <div className="flex min-w-[240px] flex-1 flex-col gap-1">
              <label htmlFor="exam-name" className="text-xs text-blue-100">
                Tên đề
              </label>
              <Input
                id="exam-name"
                className="rounded-xl border-0 bg-white/15 text-white placeholder:text-blue-200"
                value={meta.name}
                onChange={(e) => setMeta({ ...meta, name: e.target.value })}
              />
            </div>
            <div className="flex w-32 flex-col gap-1">
              <label htmlFor="exam-duration" className="text-xs text-blue-100">
                Thời gian (phút)
              </label>
              <Input
                id="exam-duration"
                type="number"
                min={1}
                max={180}
                className="rounded-xl border-0 bg-white/15 text-white"
                value={meta.durationMin}
                onChange={(e) =>
                  setMeta({ ...meta, durationMin: Number(e.target.value) })
                }
              />
            </div>
            <Button
              className="rounded-xl bg-white text-blue-700 hover:bg-blue-50"
              disabled={!metaDirty || !meta.name.trim() || updateExam.isPending}
              onClick={() =>
                updateExam.mutate(
                  { name: meta.name.trim(), durationMin: meta.durationMin },
                  {
                    onSuccess: () => showSuccessToast("Đã lưu thông tin đề"),
                    onError: (e) => showErrorToast(e.message),
                  },
                )
              }
            >
              Lưu thông tin đề
            </Button>
          </div>
        )}
      </div>

      {draft && (
        <div className="grid gap-4 lg:grid-cols-[1fr_340px]">
          {/* Nội dung câu hỏi (chỉnh sửa được) */}
          <div className="flex flex-col gap-4 rounded-2xl border bg-card p-5 shadow-sm">
            <div className="flex items-center justify-between">
              <span className="rounded-full bg-blue-100 px-3 py-0.5 text-xs font-semibold text-blue-700">
                Câu {draft.no} • Part {draft.part}
              </span>
              <Button
                className="rounded-xl"
                disabled={!dirty || save.isPending}
                onClick={() =>
                  save.mutate(draft, {
                    onSuccess: () => showSuccessToast(`Đã lưu câu ${draft.no}`),
                    onError: (e) => showErrorToast(e.message),
                  })
                }
              >
                Lưu chỉnh sửa
              </Button>
            </div>

            {draft.part !== 5 && (
              <div className="flex flex-col gap-1">
                <p className="text-xs font-medium text-muted-foreground">
                  {draft.passageTitle || "Bài đọc"}
                </p>
                <textarea
                  className={cn(
                    textareaClass,
                    "bg-amber-50 dark:bg-amber-950/20",
                  )}
                  rows={8}
                  value={draft.passage}
                  onChange={(e) => set({ passage: e.target.value })}
                />
              </div>
            )}

            <div className="flex flex-col gap-1">
              <p className="text-xs font-medium text-muted-foreground">
                Nội dung câu hỏi
              </p>
              <textarea
                className={textareaClass}
                rows={2}
                value={draft.text}
                onChange={(e) => set({ text: e.target.value })}
              />
            </div>

            <div className="flex flex-col gap-2">
              <p className="text-xs font-medium text-muted-foreground">
                Các đáp án – chọn vòng tròn để đặt đáp án đúng
              </p>
              {draft.options.map((opt, i) => {
                const letter = "ABCD"[i]
                const correct = draft.correct === i
                return (
                  <div
                    // biome-ignore lint/suspicious/noArrayIndexKey: 4 đáp án cố định
                    key={i}
                    className={cn(
                      "flex items-center gap-3 rounded-xl border-2 px-3 py-2 transition-colors",
                      correct &&
                        "border-green-600 bg-green-50 dark:bg-green-950/30",
                    )}
                  >
                    <input
                      type="radio"
                      name="correct"
                      checked={correct}
                      onChange={() => set({ correct: i })}
                      aria-label={`Đáp án đúng là ${letter}`}
                    />
                    <span
                      className={cn(
                        "flex h-8 w-8 shrink-0 items-center justify-center rounded-full border text-sm font-bold",
                        correct && "border-green-600 bg-green-600 text-white",
                      )}
                    >
                      {letter}
                    </span>
                    <Input
                      value={opt}
                      className="border-0 shadow-none focus-visible:ring-0"
                      onChange={(e) => {
                        const next = [...draft.options]
                        next[i] = e.target.value
                        set({ options: next })
                      }}
                    />
                    {correct && (
                      <span className="flex items-center gap-1 whitespace-nowrap text-xs font-semibold text-green-700">
                        <Check className="h-4 w-4" /> Đáp án đúng
                      </span>
                    )}
                  </div>
                )
              })}
            </div>

            <div className="flex flex-wrap gap-x-6 gap-y-2 rounded-xl bg-muted/60 px-3 py-2 text-sm">
              <label className="flex items-center gap-2">
                <input
                  type="checkbox"
                  checked={draft.shuffleQuestion}
                  onChange={(e) => set({ shuffleQuestion: e.target.checked })}
                />
                Hoán vị câu hỏi (thẻ SHUFFLE_Q)
              </label>
              <label className="flex items-center gap-2">
                <input
                  type="checkbox"
                  checked={draft.shuffleOptions}
                  onChange={(e) => set({ shuffleOptions: e.target.checked })}
                />
                Hoán vị đáp án (thẻ SHUFFLE_A)
              </label>
            </div>

            <div className="flex flex-col gap-1">
              <label
                htmlFor="hint"
                className="text-xs font-medium text-muted-foreground"
              >
                Gợi ý câu trả lời
              </label>
              <Input
                id="hint"
                className="rounded-xl"
                value={draft.hint}
                onChange={(e) => set({ hint: e.target.value })}
              />
            </div>
          </div>

          {/* Điều hướng câu hỏi */}
          <div className="flex flex-col gap-4 self-start rounded-2xl border bg-card p-5 shadow-sm lg:sticky lg:top-20">
            <div className="flex gap-2">
              {PARTS.map((p) => (
                <button
                  type="button"
                  key={p.part}
                  onClick={() =>
                    gotoQuestion(
                      exam.questions.find((x) => x.part === p.part)?.no ??
                        currentNo,
                    )
                  }
                  className={cn(
                    "rounded-full border px-4 py-1 text-sm font-semibold transition-colors",
                    draft.part === p.part
                      ? "border-primary bg-primary text-primary-foreground"
                      : "hover:bg-muted",
                  )}
                >
                  Part {p.part}
                </button>
              ))}
            </div>
            <div>
              <p className="mb-1 text-xs text-muted-foreground">
                Câu {PARTS.find((p) => p.part === draft.part)?.range}
              </p>
              <div className="flex flex-wrap gap-1.5">
                {exam.questions
                  .filter((x) => x.part === draft.part)
                  .map((x) => (
                    <button
                      type="button"
                      key={x.no}
                      onClick={() => gotoQuestion(x.no)}
                      className={cn(
                        "h-8 w-10 rounded-lg border text-xs font-medium",
                        x.no === currentNo &&
                          "border-primary bg-primary text-primary-foreground",
                      )}
                    >
                      {x.no}
                    </button>
                  ))}
              </div>
            </div>
            <div className="flex items-center justify-between">
              <Button
                variant="outline"
                className="rounded-xl"
                disabled={idx <= 0}
                onClick={() => go(-1)}
              >
                ← Trước
              </Button>
              <span className="rounded-lg border px-3 py-1 text-sm">
                {idx + 1} / {exam.questions.length}
              </span>
              <Button
                className="rounded-xl"
                disabled={idx >= exam.questions.length - 1}
                onClick={() => go(1)}
              >
                Tiếp →
              </Button>
            </div>
            {dirty && (
              <p className="text-xs text-amber-700">
                Có thay đổi chưa lưu ở câu này.
              </p>
            )}
          </div>
        </div>
      )}
    </div>
  )
}

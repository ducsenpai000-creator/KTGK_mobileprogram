import { createFileRoute, Link } from "@tanstack/react-router"
import { Clock, FileText, Trash2, Upload } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import useCustomToast from "@/hooks/useCustomToast"
import {
  useDeleteExam,
  useExams,
  usePublishExam,
  useUnpublishExam,
} from "@/lib/examApi"
import { cn } from "@/lib/utils"

export const Route = createFileRoute("/_layout/exams/")({
  component: ExamList,
  head: () => ({ meta: [{ title: "Đề thi - TOEIC Reading" }] }),
})

type Filter = "all" | "published" | "draft"

function ExamList() {
  const { data: exams = [], isLoading, error } = useExams()
  const publish = usePublishExam()
  const unpublish = useUnpublishExam()
  const del = useDeleteExam()
  const { showSuccessToast, showErrorToast } = useCustomToast()
  const [filter, setFilter] = useState<Filter>("all")

  const published = exams.filter((e) => e.status === "published").length
  const draft = exams.length - published
  const shown = exams.filter((e) => filter === "all" || e.status === filter)

  const tabs: { key: Filter; label: string; n: number }[] = [
    { key: "all", label: "Tất cả", n: exams.length },
    { key: "published", label: "Đã xuất bản", n: published },
    { key: "draft", label: "Nháp", n: draft },
  ]

  return (
    <div className="flex flex-col gap-6">
      <div className="rounded-3xl bg-gradient-to-br from-blue-800 to-blue-600 p-6 text-white shadow-lg">
        <div className="flex items-start justify-between gap-4">
          <div>
            <h1 className="text-2xl font-bold">Xin chào, Giảng viên 👋</h1>
            <p className="text-sm text-blue-100">
              Quản lý đề TOEIC Reading • Nhóm 6
            </p>
          </div>
          <Button
            asChild
            className="rounded-full bg-white text-blue-700 hover:bg-blue-50"
          >
            <Link to="/exams/import">
              <Upload /> Import đề (Word/PDF)
            </Link>
          </Button>
        </div>
        <div className="mt-5 grid grid-cols-3 gap-3">
          {[
            { v: exams.length, l: "Tổng số đề" },
            { v: published, l: "Đã xuất bản" },
            { v: draft, l: "Đang soạn (nháp)" },
          ].map((s) => (
            <div key={s.l} className="rounded-2xl bg-white/15 px-4 py-3">
              <div className="text-3xl font-bold">{s.v}</div>
              <div className="text-xs text-blue-100">{s.l}</div>
            </div>
          ))}
        </div>
      </div>

      {error && (
        <div className="rounded-2xl border border-red-300 bg-red-50 p-4 text-sm text-red-700">
          Không kết nối được backend. Hãy chạy{" "}
          <code>python -m uvicorn toeic_server:app --port 8000</code> trong thư
          mục backend.
        </div>
      )}

      <div className="flex gap-2">
        {tabs.map((t) => (
          <button
            type="button"
            key={t.key}
            onClick={() => setFilter(t.key)}
            className={cn(
              "rounded-full border px-4 py-1.5 text-sm font-medium transition-colors",
              filter === t.key
                ? "border-primary bg-primary text-primary-foreground"
                : "bg-card hover:bg-muted",
            )}
          >
            {t.label} ({t.n})
          </button>
        ))}
      </div>

      {isLoading && <p className="text-muted-foreground">Đang tải…</p>}

      <div className="grid gap-4 md:grid-cols-2">
        {shown.map((e) => (
          <div
            key={e.id}
            className="flex flex-col gap-3 rounded-2xl border bg-card p-5 shadow-sm"
          >
            <div className="flex items-center justify-between">
              {e.status === "published" ? (
                <span className="rounded-full bg-green-100 px-3 py-0.5 text-xs font-semibold text-green-700">
                  ● Đã xuất bản
                </span>
              ) : (
                <span className="rounded-full bg-amber-100 px-3 py-0.5 text-xs font-semibold text-amber-700">
                  ● Nháp
                </span>
              )}
              <span className="text-xs text-muted-foreground">
                Part 5 • 6 • 7
              </span>
            </div>
            <h2 className="text-lg font-bold leading-snug">{e.name}</h2>
            <div className="flex gap-4 text-sm text-muted-foreground">
              <span className="flex items-center gap-1">
                <Clock className="h-4 w-4" /> {e.durationMin} phút
              </span>
              <span className="flex items-center gap-1">
                <FileText className="h-4 w-4" /> {e.questionCount} câu
              </span>
            </div>
            {e.sourceFilename && (
              <p className="truncate text-xs text-muted-foreground">
                Nguồn: {e.sourceFilename}
              </p>
            )}

            <div className="mt-1 flex gap-2">
              <Button asChild className="flex-1 rounded-xl">
                <Link to="/exams/$examId" params={{ examId: e.id }}>
                  Xem trước &amp; chỉnh sửa
                </Link>
              </Button>
              {e.status === "draft" ? (
                <Button
                  variant="outline"
                  className="rounded-xl border-green-600 text-green-700 hover:bg-green-50"
                  disabled={publish.isPending}
                  onClick={() =>
                    publish.mutate(e.id, {
                      onSuccess: () =>
                        showSuccessToast(`Đã xuất bản "${e.name}"`),
                      onError: (er) => showErrorToast(er.message),
                    })
                  }
                >
                  Xuất bản
                </Button>
              ) : (
                <Button
                  variant="outline"
                  className="rounded-xl"
                  disabled={unpublish.isPending}
                  onClick={() =>
                    unpublish.mutate(e.id, {
                      onSuccess: () => showSuccessToast("Đã đóng ca thi"),
                      onError: (er) => showErrorToast(er.message),
                    })
                  }
                >
                  Đóng ca thi
                </Button>
              )}
              <Button
                variant="outline"
                size="icon"
                className="rounded-xl text-red-600 hover:bg-red-50"
                aria-label="Xóa đề"
                disabled={del.isPending}
                onClick={() => {
                  if (
                    window.confirm(`Xóa đề "${e.name}"? Không thể hoàn tác.`)
                  ) {
                    del.mutate(e.id, {
                      onSuccess: () => showSuccessToast("Đã xóa đề"),
                      onError: (er) => showErrorToast(er.message),
                    })
                  }
                }}
              >
                <Trash2 className="h-4 w-4" />
              </Button>
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}

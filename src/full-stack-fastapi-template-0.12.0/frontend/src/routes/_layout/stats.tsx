import { createFileRoute } from "@tanstack/react-router"
import { useState } from "react"

import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select"
import { useExamStats, useExams } from "@/lib/examApi"

export const Route = createFileRoute("/_layout/stats")({
  component: Stats,
  head: () => ({ meta: [{ title: "Thống kê - TOEIC Reading" }] }),
})

function Stats() {
  const { data: allExams = [] } = useExams()
  const exams = allExams.filter((e) => e.status === "published")
  const [picked, setPicked] = useState("")
  const examId = picked || exams[0]?.id
  const { data: stats, isLoading } = useExamStats(examId)

  if (exams.length === 0) {
    return (
      <p className="text-muted-foreground">
        Chưa có đề nào được xuất bản để thống kê.
      </p>
    )
  }

  const pct = stats
    ? Math.round((stats.avg / Math.max(1, stats.totalQuestions)) * 100)
    : 0

  return (
    <div className="flex flex-col gap-5">
      <div className="rounded-3xl bg-gradient-to-br from-blue-800 to-blue-600 p-6 text-white shadow-lg">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <p className="text-xs text-blue-100">Thống kê</p>
            <h1 className="text-xl font-bold">
              {stats?.examName ?? "Đang tải…"}
            </h1>
          </div>
          <Select value={examId} onValueChange={setPicked}>
            <SelectTrigger className="w-[260px] rounded-full border-0 bg-white text-blue-800">
              <SelectValue placeholder="Chọn đề" />
            </SelectTrigger>
            <SelectContent>
              {exams.map((e) => (
                <SelectItem key={e.id} value={e.id}>
                  {e.name}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
        <div className="mt-5 grid grid-cols-2 gap-3 sm:grid-cols-4">
          {[
            { v: stats?.attempts ?? "–", l: "Lượt làm bài" },
            {
              v: stats ? String(stats.avg).replace(".", ",") : "–",
              l: `Điểm TB (đúng/${stats?.totalQuestions ?? 100})`,
            },
            { v: stats ? `${pct}%` : "–", l: "Tỷ lệ đúng TB" },
            {
              v: stats ? String(stats.avgScore495).replace(".", ",") : "–",
              l: "Điểm ước tính TB (/495)",
            },
          ].map((s) => (
            <div key={s.l} className="rounded-2xl bg-white/15 px-4 py-3">
              <div className="text-3xl font-bold">{s.v}</div>
              <div className="text-xs text-blue-100">{s.l}</div>
            </div>
          ))}
        </div>
      </div>

      <div className="rounded-2xl border bg-card p-5 shadow-sm">
        <h2 className="mb-3 font-bold">
          Top 10 câu sinh viên làm sai nhiều nhất
        </h2>
        {isLoading && <p className="text-muted-foreground">Đang tải…</p>}
        {stats && stats.wrong.length === 0 && (
          <p className="text-sm text-muted-foreground">
            Chưa có lượt làm bài nào cho đề này.
          </p>
        )}
        <div className="flex flex-col gap-3">
          {stats?.wrong.map((w, i) => (
            <div key={w.no} className="flex items-center gap-3">
              <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-red-50 text-xs font-bold text-red-600">
                {i + 1}
              </span>
              <div className="w-24 shrink-0 text-sm">
                <b>Câu {w.no}</b>
                <div className="text-xs text-muted-foreground">
                  Part {w.part}
                </div>
              </div>
              <div className="flex-1">
                <div className="h-2 overflow-hidden rounded-full bg-muted">
                  <div
                    className="h-full rounded-full bg-red-500"
                    style={{ width: `${Math.min(100, w.wrongRate)}%` }}
                  />
                </div>
              </div>
              <div className="w-28 shrink-0 text-right text-sm">
                <b>{w.wrongCount}</b> SV
                <span className="text-xs text-muted-foreground">
                  {" "}
                  ({w.wrongRate}%)
                </span>
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}

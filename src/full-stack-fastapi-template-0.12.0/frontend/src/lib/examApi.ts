// Gọi API backend (toeic_server.py, FastAPI + SQL Server/SQLite) cho giao diện giảng viên.
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query"

const BASE = `${import.meta.env.VITE_API_URL ?? ""}/api/v1`

export interface ExamSummary {
  id: string
  name: string
  description: string | null
  durationMin: number
  status: "draft" | "published"
  questionCount: number
  sourceFilename: string | null
  createdAt: string
  publishedAt: string | null
}

export interface Question {
  no: number
  part: 5 | 6 | 7
  passageId: number | null
  passageTitle: string
  passage: string
  text: string
  options: string[]
  correct: number // 0=A .. 3=D
  hint: string
  shuffleQuestion: boolean
  shuffleOptions: boolean
}

export interface ExamDetail extends ExamSummary {
  questions: Question[]
}

export interface WrongStat {
  no: number
  part: 5 | 6 | 7
  wrongCount: number
  wrongRate: number
}

export interface ExamStats {
  examId: string
  examName: string
  attempts: number
  avg: number
  avgScore495: number
  totalQuestions: number
  wrong: WrongStat[]
}

/** Lỗi trả về từ API; `errors` có giá trị khi import file Word thất bại. */
export class ApiError extends Error {
  errors: string[]
  constructor(message: string, errors: string[] = []) {
    super(message)
    this.errors = errors
  }
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const token = localStorage.getItem("access_token")
  const res = await fetch(`${BASE}${path}`, {
    ...init,
    headers: {
      ...(init?.headers as Record<string, string> | undefined),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
  })
  if (res.status === 401) {
    localStorage.removeItem("access_token")
    window.location.href = "/login"
  }
  if (!res.ok) {
    let message = `Lỗi ${res.status}`
    let errors: string[] = []
    try {
      const body = await res.json()
      const d = body.detail
      if (typeof d === "string") message = d
      else if (d?.message) {
        message = d.message
        errors = d.errors ?? []
      }
    } catch {
      /* không có JSON */
    }
    throw new ApiError(message, errors)
  }
  if (res.status === 204) return undefined as T
  return res.json()
}

export const useExams = () =>
  useQuery({
    queryKey: ["exams"],
    queryFn: () => request<ExamSummary[]>("/exams"),
  })

export const useExam = (id: string) =>
  useQuery({
    queryKey: ["exam", id],
    queryFn: () => request<ExamDetail>(`/exams/${id}`),
  })

export const useExamStats = (id: string | undefined) =>
  useQuery({
    queryKey: ["stats", id],
    queryFn: () => request<ExamStats>(`/exams/${id}/stats`),
    enabled: !!id,
  })

export function useImportExam() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (file: File) => {
      const form = new FormData()
      form.append("file", file)
      return request<ExamDetail>("/exams/import", {
        method: "POST",
        body: form,
      })
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ["exams"] }),
  })
}

export function usePublishExam() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (id: string) =>
      request<ExamSummary>(`/exams/${id}/publish`, { method: "POST" }),
    onSuccess: (_d, id) => {
      qc.invalidateQueries({ queryKey: ["exams"] })
      qc.invalidateQueries({ queryKey: ["exam", id] })
    },
  })
}

export function useUnpublishExam() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (id: string) =>
      request<ExamSummary>(`/exams/${id}/unpublish`, { method: "POST" }),
    onSuccess: (_d, id) => {
      qc.invalidateQueries({ queryKey: ["exams"] })
      qc.invalidateQueries({ queryKey: ["exam", id] })
    },
  })
}

export function useDeleteExam() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (id: string) =>
      request<void>(`/exams/${id}`, { method: "DELETE" }),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["exams"] }),
  })
}

export function useSaveQuestion(examId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (q: Question) =>
      request<Question>(`/exams/${examId}/questions/${q.no}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          passage: q.passage,
          passageTitle: q.passageTitle,
          text: q.text,
          options: q.options,
          correct: q.correct,
          hint: q.hint,
          shuffleQuestion: q.shuffleQuestion,
          shuffleOptions: q.shuffleOptions,
        }),
      }),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["exam", examId] }),
  })
}

export function useUpdateExam(examId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (patch: { name?: string; durationMin?: number }) =>
      request<ExamDetail>(`/exams/${examId}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(patch),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["exams"] })
      qc.invalidateQueries({ queryKey: ["exam", examId] })
    },
  })
}

import { createFileRoute, useNavigate } from "@tanstack/react-router"
import { CircleX, FileUp, Loader2 } from "lucide-react"
import { useRef, useState } from "react"

import { Button } from "@/components/ui/button"
import useCustomToast from "@/hooks/useCustomToast"
import { useImportExam } from "@/lib/examApi"
import { cn } from "@/lib/utils"

export const Route = createFileRoute("/_layout/exams/import")({
  component: ImportExam,
  head: () => ({ meta: [{ title: "Import đề - TOEIC Reading" }] }),
})

function ImportExam() {
  const inputRef = useRef<HTMLInputElement>(null)
  const [dragging, setDragging] = useState(false)
  const [errors, setErrors] = useState<string[]>([])
  const [failMessage, setFailMessage] = useState("")
  const [fileName, setFileName] = useState("")
  const navigate = useNavigate()
  const { showSuccessToast } = useCustomToast()
  const importExam = useImportExam()

  function handleFile(file: File | undefined) {
    if (!file) return
    setFileName(file.name)
    setErrors([])
    setFailMessage("")
    if (!/\.(docx|pdf)$/i.test(file.name)) {
      setFailMessage("File phải có định dạng .docx (Word) hoặc .pdf")
      return
    }
    importExam.mutate(file, {
      onSuccess: (exam) => {
        showSuccessToast("Import thành công, đề ở trạng thái Nháp")
        navigate({ to: "/exams/$examId", params: { examId: exam.id } })
      },
      onError: (e) => {
        setFailMessage(e.message)
        setErrors(
          "errors" in e ? ((e as { errors: string[] }).errors ?? []) : [],
        )
      },
    })
  }

  function reset() {
    setErrors([])
    setFailMessage("")
    setFileName("")
    if (inputRef.current) inputRef.current.value = ""
  }

  const failed = failMessage !== ""

  return (
    <div className="flex flex-col gap-6 max-w-3xl">
      <div>
        <h1 className="text-2xl font-bold tracking-tight">
          Import đề thi từ file Word hoặc PDF
        </h1>
        <p className="text-muted-foreground">
          File phải đúng định dạng thẻ. Nếu có lỗi, hệ thống dừng và không lưu
          dữ liệu nào.
        </p>
      </div>

      <button
        type="button"
        disabled={importExam.isPending}
        onClick={() => inputRef.current?.click()}
        onDragOver={(e) => {
          e.preventDefault()
          setDragging(true)
        }}
        onDragLeave={() => setDragging(false)}
        onDrop={(e) => {
          e.preventDefault()
          setDragging(false)
          handleFile(e.dataTransfer.files[0])
        }}
        className={cn(
          "flex flex-col items-center gap-1 rounded-3xl border-2 border-dashed border-blue-300 bg-blue-50 px-4 py-10 text-blue-900 transition-colors hover:bg-blue-100 dark:bg-blue-950/30 dark:text-blue-200",
          dragging && "bg-blue-100",
        )}
      >
        {importExam.isPending ? (
          <Loader2 className="h-8 w-8 animate-spin" />
        ) : (
          <FileUp className="h-8 w-8" />
        )}
        <b className="text-base">
          {importExam.isPending
            ? "Đang kiểm tra file…"
            : "Kéo thả file .docx hoặc .pdf vào đây"}
        </b>
        <span className="text-sm">
          hoặc bấm để chọn file{fileName && ` • ${fileName}`}
        </span>
      </button>
      <input
        ref={inputRef}
        type="file"
        accept=".docx,.pdf"
        className="hidden"
        onChange={(e) => handleFile(e.target.files?.[0])}
      />

      {failed && (
        <div className="rounded-2xl border border-red-300 bg-red-50 p-4 text-sm dark:bg-red-950/30">
          <h4 className="mb-1 flex items-center gap-2 font-semibold text-red-600">
            <CircleX className="h-4 w-4" />
            {failMessage}
          </h4>
          {errors.length > 0 && (
            <>
              <p className="mb-1">Vui lòng sửa file rồi tải lại:</p>
              <ul className="ml-5 list-disc">
                {errors.map((er) => (
                  <li key={er}>{er}</li>
                ))}
              </ul>
            </>
          )}
        </div>
      )}

      {failed && (
        <div>
          <Button onClick={reset}>Chọn file khác</Button>
        </div>
      )}
    </div>
  )
}

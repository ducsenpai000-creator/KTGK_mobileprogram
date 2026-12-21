import { Link } from "@tanstack/react-router"
import { GraduationCap } from "lucide-react"

import { cn } from "@/lib/utils"

interface LogoProps {
  variant?: "full" | "icon" | "responsive"
  className?: string
  asLink?: boolean
}

export function Logo({
  variant = "full",
  className,
  asLink = true,
}: LogoProps) {
  const content = (
    <span
      className={cn(
        "flex items-center gap-2 text-primary font-bold text-lg",
        className,
      )}
    >
      <GraduationCap className="size-6 shrink-0" />
      <span
        className={cn(
          variant === "icon" && "hidden",
          variant === "responsive" && "group-data-[collapsible=icon]:hidden",
        )}
      >
        TOEIC Admin
      </span>
    </span>
  )

  if (!asLink) {
    return content
  }

  return <Link to="/exams">{content}</Link>
}

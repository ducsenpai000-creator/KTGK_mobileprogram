"""
Database engine & session helper for TOEIC Reading Backend.

Priority:
  1. Environment variable `DATABASE_URL` (e.g. mssql+pyodbc://@localhost/TOEIC_Reading_DB?...)
  2. Default local SQLite DB (`sqlite:///./toeic_reading.db`) for zero-setup testing/demo
"""

from __future__ import annotations

import os
from collections.abc import Generator
from pathlib import Path

from sqlmodel import Session, SQLModel, create_engine

BASE_DIR = Path(__file__).resolve().parent.parent
DEFAULT_SQLITE_URL = f"sqlite:///{(BASE_DIR / 'toeic_reading.db').as_posix()}"


def get_database_url() -> str:
    url = os.getenv("DATABASE_URL", "").strip()
    if url:
        return url
    # Try reading backend/.env if present
    env_file = BASE_DIR / ".env"
    if env_file.exists():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("DATABASE_URL=") and not line.startswith("#"):
                val = line.split("=", 1)[1].strip().strip('"').strip("'")
                if val and "${" not in val:
                    return val
    return DEFAULT_SQLITE_URL


DATABASE_URL = get_database_url()

connect_args: dict = {}
if DATABASE_URL.startswith("sqlite"):
    connect_args = {"check_same_thread": False}

engine = create_engine(
    DATABASE_URL,
    echo=False,
    pool_pre_ping=True,
    connect_args=connect_args,
)


def create_toeic_tables() -> None:
    # Ensure models are imported before create_all
    import app.toeic_models  # noqa: F401

    SQLModel.metadata.create_all(engine)


def get_session() -> Generator[Session, None, None]:
    with Session(engine) as session:
        yield session

from contextlib import asynccontextmanager
from pathlib import Path

import sentry_sdk
from fastapi import FastAPI
from fastapi.routing import APIRoute
from starlette.middleware.cors import CORSMiddleware

from app.api.main import api_router
from sqlmodel import Session, SQLModel

from app import crud
from app.core.config import settings
from app.models import UserCreate
from app.core.db import engine, init_db
from app.toeic_db import create_toeic_tables

GUEST_EMAIL = "khach@demo.edu.vn"
GUEST_PASSWORD = "khach12345"  # công khai có chủ đích: tài khoản chỉ có quyền xem

FRONTEND_DIR = Path(__file__).parent / "frontend"


def custom_generate_unique_id(route: APIRoute) -> str:
    return f"{route.tags[0]}-{route.name}"


if settings.SENTRY_DSN and settings.FASTAPI_ENV != "development":
    sentry_sdk.init(dsn=str(settings.SENTRY_DSN), enable_tracing=True)

@asynccontextmanager
async def lifespan(_app: FastAPI):
    # Tạo các bảng đề thi TOEIC (SQL Server) nếu chưa có
    create_toeic_tables()
    # Bảng người dùng của template (đăng nhập giảng viên) + tài khoản FIRST_SUPERUSER
    SQLModel.metadata.create_all(engine)
    with Session(engine) as session:
        init_db(session)
        # Tài khoản khách (chỉ xem) để người ngoài dùng thử giao diện giảng viên
        if not crud.get_user_by_email(session=session, email=GUEST_EMAIL):
            crud.create_user(
                session=session,
                user_create=UserCreate(
                    email=GUEST_EMAIL,
                    password=GUEST_PASSWORD,
                    full_name="Khách (chỉ xem)",
                    is_superuser=False,
                ),
            )
    yield


app = FastAPI(
    lifespan=lifespan,
    title=settings.PROJECT_NAME,
    openapi_url=f"{settings.API_V1_STR}/openapi.json",
    generate_unique_id_function=custom_generate_unique_id,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[settings.FRONTEND_HOST],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(api_router, prefix=settings.API_V1_STR)
app.frontend("/", directory=FRONTEND_DIR, fallback="index.html")

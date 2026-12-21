from fastapi import APIRouter, Depends

from app.api.deps import get_current_user
from app.api.routes import exams, items, login, private, student, users, utils
from app.core.config import settings

api_router = APIRouter()
api_router.include_router(login.router)
api_router.include_router(users.router)
api_router.include_router(utils.router)
api_router.include_router(items.router)
api_router.include_router(exams.router, dependencies=[Depends(get_current_user)])
api_router.include_router(student.router)


if settings.FASTAPI_ENV == "development":
    api_router.include_router(private.router)

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request
from sqlalchemy import Engine, text
from sqlalchemy.exc import SQLAlchemyError

from database import migrate, open_database
from models import QuizResponse

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
  engine = open_database()
  try:
    migrate(engine)
    app.state.engine = engine
    yield
  finally:
    engine.dispose()


app = FastAPI(lifespan=lifespan)


def probe(engine: Engine, query: str) -> None:
  try:
    with engine.connect() as connection:
      connection.execute(text(query)).first()
  except SQLAlchemyError:
    raise HTTPException(status_code=503, detail="Database unavailable") from None


@app.get("/api/health")
def health(request: Request) -> dict[str, str]:
  probe(request.app.state.engine, "SELECT 1")
  return {"status": "ok"}


@app.get("/api/ping")
def ping(request: Request) -> str:
  probe(request.app.state.engine, "SELECT id FROM quizzes LIMIT 1")
  return "pong"


@app.get("/api/quizzes")
def quizzes(request: Request) -> list[QuizResponse]:
  try:
    with request.app.state.engine.connect() as connection:
      rows = connection.execute(text("SELECT id, name FROM quizzes ORDER BY id ASC"))
      return [QuizResponse(id=str(row.id), name=row.name) for row in rows]
  except SQLAlchemyError:
    logger.exception("Failed to list quizzes")
    raise HTTPException(status_code=503, detail="Database unavailable") from None

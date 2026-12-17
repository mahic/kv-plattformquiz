from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy import Engine, text
from sqlalchemy.exc import IntegrityError, ProgrammingError
from testcontainers.community.postgres import PostgresContainer

from database import open_database
from main import app, lifespan
from models import Quiz


@pytest.fixture
def postgres(monkeypatch):
  with PostgresContainer("postgres:16", driver="psycopg") as container:
    monkeypatch.setenv("PGHOST", container.get_container_host_ip())
    monkeypatch.setenv("PGPORT", str(container.get_exposed_port(5432)))
    monkeypatch.setenv("PGDATABASE", container.dbname)
    monkeypatch.setenv("PGUSER", container.username)
    monkeypatch.setenv("PGPASSWORD", container.password)
    yield container


@pytest.fixture
def client(postgres):
  with TestClient(app) as client:
    yield client


def test_health(client):
  response = client.get("/api/health")
  assert response.status_code == 200
  assert response.json() == {"status": "ok"}


def assert_unavailable(response):
  assert response.status_code == 503
  assert response.json() == {"detail": "Database unavailable"}


def test_ping_requires_table_but_not_rows(client):
  response = client.get("/api/ping")
  assert response.status_code == 200
  assert response.json() == "pong"
  with app.state.engine.begin() as connection:
    connection.execute(text("INSERT INTO quizzes (name) VALUES ('First')"))
  assert client.get("/api/ping").json() == "pong"
  with app.state.engine.begin() as connection:
    connection.execute(text("DROP TABLE quizzes"))
  assert_unavailable(client.get("/api/ping"))
  assert client.get("/api/health").status_code == 200


def test_database_outage(client, postgres):
  postgres.get_wrapped_container().stop(timeout=1)
  for path in ("/api/health", "/api/ping"):
    assert_unavailable(client.get(path))


def test_schema_and_model(client):
  engine: Engine = app.state.engine
  with engine.begin() as connection:
    columns = connection.execute(text("""
      SELECT column_name, data_type, is_nullable, identity_generation, column_default
      FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'quizzes'
      ORDER BY ordinal_position
    """)).all()
    assert columns == [
      ("id", "bigint", "NO", "ALWAYS", None),
      ("name", "text", "NO", None, None),
      ("created_at", "timestamp with time zone", "NO", None, "now()"),
      ("modified_at", "timestamp with time zone", "NO", None, "now()"),
    ]
    assert connection.scalar(text("""
      SELECT pg_get_constraintdef(oid) FROM pg_constraint
      WHERE conrelid = 'quizzes'::regclass AND contype = 'p'
    """)) == "PRIMARY KEY (id)"
    row = connection.execute(text(
      "INSERT INTO quizzes (name) VALUES ('First') RETURNING *"
    )).mappings().one()
    quiz = Quiz.model_validate(row)
    assert quiz.created_at == quiz.modified_at
    assert connection.scalar(text(
      "UPDATE quizzes SET name = name RETURNING modified_at"
    )) == quiz.modified_at
    updated = Quiz.model_validate(connection.execute(text(
      "UPDATE quizzes SET name = 'Second' RETURNING *"
    )).mappings().one())
    assert updated.created_at == quiz.created_at
    assert updated.modified_at > quiz.modified_at

  for name in (None, "", " \t\n"):
    with pytest.raises(IntegrityError), engine.begin() as connection:
      connection.execute(
        text("INSERT INTO quizzes (name) VALUES (:name)"), {"name": name}
      )
    with pytest.raises(ValidationError):
      Quiz.model_validate({**quiz.model_dump(), "name": name})


def test_concurrent_then_repeated_startup(postgres):
  ready = Barrier(2)

  def start():
    ready.wait(timeout=10)
    with TestClient(FastAPI(lifespan=lifespan)):
      pass

  with ThreadPoolExecutor(max_workers=2) as pool:
    futures = [pool.submit(start) for _ in range(2)]
    for future in futures:
      future.result(timeout=30)

  with TestClient(app) as client:
    assert client.get("/api/ping").json() == "pong"
    with app.state.engine.connect() as connection:
      revisions = connection.execute(text("SELECT version_num FROM alembic_version"))
      assert revisions.scalar_one() == "0001_quizzes"


def test_migration_failure_aborts_startup_and_releases_lock(postgres):
  engine = open_database()
  try:
    with engine.begin() as connection:
      connection.execute(text("CREATE TABLE quizzes (conflict int)"))
    with pytest.raises(ProgrammingError), TestClient(app):
      pytest.fail("startup accepted a conflicting schema")
    with engine.begin() as connection:
      assert connection.scalar(text("SELECT to_regclass('alembic_version')")) is None
      connection.execute(text("DROP TABLE quizzes"))
    with TestClient(app) as client:
      assert client.get("/api/ping").json() == "pong"
  finally:
    engine.dispose()

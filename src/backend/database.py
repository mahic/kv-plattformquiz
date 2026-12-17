from pathlib import Path

from alembic import command
from alembic.config import Config
from sqlalchemy import Engine, create_engine, text


def open_database() -> Engine:
  # Leave connection parameters to libpq, including PGHOST socket directories.
  return create_engine(
    "postgresql+psycopg://",
    connect_args={"connect_timeout": 5},
    pool_pre_ping=True,
  )


def migrate(engine: Engine) -> None:
  config = Config()
  config.set_main_option("script_location", str(Path(__file__).with_name("migrations")))
  with engine.begin() as connection:
    # All replicas acquire the same transaction lock before reading alembic_version.
    connection.execute(text("SELECT pg_advisory_xact_lock(714932081)"))
    config.attributes["connection"] = connection
    command.upgrade(config, "head")

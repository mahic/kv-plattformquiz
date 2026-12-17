from alembic import op

revision = "0001_quizzes"
down_revision = None


def upgrade() -> None:
  op.execute("""
    CREATE TABLE quizzes (
      id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      name text NOT NULL CHECK (name ~ '[^[:space:]]'),
      created_at timestamptz NOT NULL DEFAULT now(),
      modified_at timestamptz NOT NULL DEFAULT now()
    )
  """)
  op.execute("""
    CREATE FUNCTION touch_quiz() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
      NEW.modified_at := clock_timestamp();
      RETURN NEW;
    END;
    $$
  """)
  op.execute("""
    CREATE TRIGGER quizzes_modified_at BEFORE UPDATE ON quizzes
    FOR EACH ROW WHEN (OLD.* IS DISTINCT FROM NEW.*)
    EXECUTE FUNCTION touch_quiz()
  """)


def downgrade() -> None:
  op.drop_table("quizzes")
  op.execute("DROP FUNCTION touch_quiz()")

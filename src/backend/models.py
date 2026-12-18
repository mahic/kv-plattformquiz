from pydantic import AwareDatetime, BaseModel, Field


class Quiz(BaseModel):
  id: int
  name: str = Field(pattern=r"\S")
  created_at: AwareDatetime
  modified_at: AwareDatetime


class QuizResponse(BaseModel):
  id: str
  name: str

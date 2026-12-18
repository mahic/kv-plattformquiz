export interface Quiz {
  id: string;
  name: string;
}

function isQuiz(value: unknown): value is Quiz {
  return typeof value === "object" && value !== null
    && "id" in value && typeof value.id === "string" && /^[0-9]+$/.test(value.id)
    && "name" in value && typeof value.name === "string";
}

export async function getQuizzes(
  request: (url: string, options: RequestInit) => Promise<Response> = fetch,
): Promise<Quiz[]> {
  const response = await request("/api/quizzes", {
    cache: "no-store",
    signal: AbortSignal.timeout(5000),
  });
  if (!response.ok) throw new Error("Could not load quizzes.");

  const data: unknown = await response.json();
  if (!Array.isArray(data) || !data.every(isQuiz)) {
    throw new Error("Invalid quizzes response.");
  }
  return data;
}

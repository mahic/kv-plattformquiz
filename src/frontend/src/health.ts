export async function checkHealth(
  request: (url: string, options: RequestInit) => Promise<Response> = fetch,
) {
  const response = await request("/api/health", {
    cache: "no-store",
    signal: AbortSignal.timeout(5000),
  });
  if (!response.ok) return false;

  const data: unknown = await response.json();
  return typeof data === "object" && data !== null && "status" in data && data.status === "ok";
}

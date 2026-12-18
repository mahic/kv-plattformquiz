import { expect, spyOn, test } from "bun:test";
import { getQuizzes } from "../src/quizzes";

test("requests uncached quizzes with the existing five-second timeout and preserves all rows", async () => {
  const rows = [
    { id: "2", name: "Duplicate" },
    { id: "10", name: "Duplicate" },
    { id: "9007199254740993", name: "<img src=x onerror=alert(1)>" },
  ];
  const signal = AbortSignal.abort();
  const timeout = spyOn(AbortSignal, "timeout").mockReturnValue(signal);
  try {
    const result = await getQuizzes(async (url, options) => {
      expect(url).toBe("/api/quizzes");
      expect(options.method ?? "GET").toBe("GET");
      expect(options.cache).toBe("no-store");
      expect(options.signal).toBe(signal);
      return Response.json(rows);
    });
    expect(timeout).toHaveBeenCalledWith(5000);
    expect(result).toEqual(rows);
  } finally {
    timeout.mockRestore();
  }
});

test("accepts an empty array, not an error fallback", async () => {
  expect(await getQuizzes(async () => Response.json([]))).toEqual([]);
});

test("rejects HTTP, network, timeout and invalid JSON failures", async () => {
  await expect(getQuizzes(async () =>
    Response.json({ detail: "Database unavailable" }, { status: 503 }),
  )).rejects.toThrow();
  for (const error of [
    new TypeError("Network unavailable"),
    new DOMException("Timed out", "TimeoutError"),
  ]) {
    await expect(getQuizzes(async () => { throw error; })).rejects.toThrow();
  }
  await expect(getQuizzes(async () => new Response("{"))).rejects.toThrow();
});

test("rejects malformed response shapes, including invalid rows anywhere in the array", async () => {
  for (const data of [
    null, {}, { quizzes: [] }, [null], [[]],
    [{ id: 1, name: "Quiz" }], [{ id: "1" }], [{ id: "1", name: null }],
    [{ id: "", name: "Quiz" }], [{ id: "-1", name: "Quiz" }],
    [{ id: "1.5", name: "Quiz" }], [{ id: "1e2", name: "Quiz" }],
    [{ id: "1", name: "Valid" }, { id: "2", name: 2 }],
  ]) {
    await expect(getQuizzes(async () => Response.json(data))).rejects.toThrow();
  }
});

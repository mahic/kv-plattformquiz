import { expect, test } from "bun:test";
import { checkHealth } from "../src/health";

test("checks the FastAPI health route", async () => {
  const healthy = await checkHealth(async (url) => {
    expect(url).toBe("/api/health");
    return Response.json({ status: "ok" });
  });
  expect(healthy).toBe(true);
});

test("rejects an HTTP error even when the body says ok", async () => {
  expect(await checkHealth(async () => Response.json({ status: "ok" }, { status: 503 }))).toBe(false);
});

test("does not treat an unexpected response as healthy", async () => {
  expect(await checkHealth(async () => Response.json({ status: "down" }))).toBe(false);
});

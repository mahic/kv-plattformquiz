import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { App } from "../src/App";

let container: HTMLDivElement;
let root: Root;
let request: ReturnType<typeof spyOn<typeof globalThis, "fetch">>;

beforeEach(() => {
  container = document.createElement("div");
  document.body.append(container);
  root = createRoot(container);
  request = spyOn(globalThis, "fetch");
});

afterEach(async () => {
  await act(async () => root.unmount());
  container.remove();
  request.mockRestore();
});

async function render() {
  await act(async () => root.render(<App />));
}

test("shows accessible loading, then every quiz as noninteractive text in server order", async () => {
  const response = Promise.withResolvers<Response>();
  request.mockReturnValue(response.promise);
  await render();
  expect(container.querySelector("h1")?.textContent).toBe("Plattformquiz");
  expect(container.querySelector('[role="status"]')?.textContent).toContain("Loading");
  expect(container.querySelector("ul")).toBeNull();
  await act(async () => response.resolve(Response.json([
    { id: "2", name: "Same" },
    { id: "10", name: "Same" },
    { id: "11", name: "<script>alert(1)</script>" },
  ])));
  expect(Array.from(container.querySelectorAll("ul li"), (item) => item.textContent))
    .toEqual(["Same", "Same", "<script>alert(1)</script>"]);
  expect(container.querySelector("script, a, button")).toBeNull();
  expect(container.textContent).not.toContain("Backend health");
  expect(container.textContent).not.toContain("Loading");
});

test("shows an explicit empty state only for a successful empty response", async () => {
  request.mockResolvedValue(Response.json([]));
  await render();
  expect(container.querySelector('[role="status"]')?.textContent).toBe("No quizzes available.");
  expect(container.querySelector("ul, [role=alert], button")).toBeNull();
});

test("announces an HTTP failure and retries through loading to success", async () => {
  request.mockResolvedValueOnce(Response.json({ detail: "Database unavailable" }, { status: 503 }));
  await render();
  expect(container.querySelector('[role="alert"]')?.textContent).toContain("Could not load quizzes.");
  expect(container.textContent).not.toContain("No quizzes available.");
  const retry = container.querySelector("button");
  expect(retry?.textContent).toBe("Retry");
  expect(retry?.type).toBe("button");
  const response = Promise.withResolvers<Response>();
  request.mockReturnValueOnce(response.promise);
  await act(async () => retry?.click());
  expect(container.querySelector('[role="status"]')?.textContent).toContain("Loading");
  expect(container.querySelector("button, [role=alert]")).toBeNull();
  await act(async () => response.resolve(Response.json([{ id: "1", name: "Recovered" }])));
  expect(container.querySelector("li")?.textContent).toBe("Recovered");
  expect(request).toHaveBeenCalledTimes(2);
});

test("network, timeout and malformed responses show an error, never an empty list", async () => {
  const outcomes = [
    () => Promise.reject(new TypeError("Offline")),
    () => Promise.reject(new DOMException("Timed out", "TimeoutError")),
    () => Promise.resolve(new Response("{")),
    () => Promise.resolve(Response.json([{ id: 1, name: "Invalid" }])),
  ];
  for (const outcome of outcomes) {
    request.mockReturnValueOnce(outcome());
    await render();
    expect(container.querySelector('[role="alert"]')).not.toBeNull();
    expect(container.querySelector("ul")).toBeNull();
    expect(container.textContent).not.toContain("No quizzes available.");
    await act(async () => root.unmount());
    root = createRoot(container);
  }
});

test("ignores a pending response after unmount", async () => {
  const response = Promise.withResolvers<Response>();
  request.mockReturnValue(response.promise);
  await render();
  await act(async () => root.unmount());
  await act(async () => response.resolve(Response.json([{ id: "1", name: "Late" }])));
  expect(container.textContent).toBe("");
  root = createRoot(container);
});

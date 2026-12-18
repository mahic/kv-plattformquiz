import { afterAll, beforeAll, expect, test } from "bun:test";
import { chromium, expect as browserExpect, type Browser, type Page } from "@playwright/test";
import { resolve } from "node:path";

const composeFile = resolve(import.meta.dir, "../../compose.acceptance.yaml");
const project = `quiz-acceptance-${process.pid}`;
let browser: Browser | undefined;
let page: Page;
let baseURL: string;

function compose(...args: string[]): string {
  const result = Bun.spawnSync(
    ["docker", "compose", "-f", composeFile, "-p", project, ...args],
    { stdout: "pipe", stderr: "inherit" },
  );
  if (result.exitCode !== 0) {
    throw new Error(`docker compose ${args.join(" ")} failed (${result.exitCode})`);
  }
  return result.stdout.toString().trim();
}

async function waitForAPI(): Promise<void> {
  let failure = "API not ready";
  for (let attempt = 0; attempt < 60; attempt++) {
    try {
      const response = await fetch(`${baseURL}/api/quizzes`, {
        signal: AbortSignal.timeout(2000),
      });
      if (response.ok) return;
      failure = `HTTP ${response.status}`;
    } catch (error) {
      failure = String(error);
    }
    await Bun.sleep(500);
  }
  throw new Error(`Acceptance API readiness failed: ${failure}`);
}

beforeAll(async () => {
  // Launch Chromium first so a missing browser fails before containers are created.
  browser = await chromium.launch();
  page = await browser.newPage();
  compose("up", "--build", "-d", "--wait");
  const address = compose("port", "frontend", "5173");
  expect(address).toMatch(/^127\.0\.0\.1:\d+$/);
  baseURL = `http://${address}`;
  await waitForAPI();
}, 120000);

afterAll(async () => {
  try {
    await browser?.close();
  } finally {
    compose("down", "--volumes", "--remove-orphans");
  }
}, 120000);

test("fresh PostgreSQL returns an empty list and the browser shows the empty state", async () => {
  const response = await fetch(`${baseURL}/api/quizzes`);
  expect(response.status).toBe(200);
  expect(await response.json()).toEqual([]);
  await page.goto(baseURL);
  await browserExpect(page.getByRole("heading", { name: "Plattformquiz", level: 1 })).toBeVisible();
  await browserExpect(page.getByRole("status")).toHaveText("No quizzes available.");
});

test("real persisted quizzes retain numeric order, duplicate names and exact bigint IDs", async () => {
  compose("exec", "-T", "postgres", "psql", "-U", "quiz", "-d", "quiz",
    "-v", "ON_ERROR_STOP=1", "-c",
    "INSERT INTO quizzes (id, name) OVERRIDING SYSTEM VALUE VALUES " +
    "(10, 'Same'), (2, 'Same'), (9007199254740993, '<script>example</script>');");
  const response = await fetch(`${baseURL}/api/quizzes`);
  expect(response.status).toBe(200);
  expect(await response.json()).toEqual([
    { id: "2", name: "Same" },
    { id: "10", name: "Same" },
    { id: "9007199254740993", name: "<script>example</script>" },
  ]);
  await page.reload();
  await browserExpect(page.getByRole("listitem")).toHaveText([
    "Same", "Same", "<script>example</script>",
  ]);
  await browserExpect(page.locator("li script, li a, li button")).toHaveCount(0);
});

test("official green theme and mobile layout are applied in a real browser", async () => {
  await page.setViewportSize({ width: 375, height: 812 });
  const styles = await page.evaluate(() => ({
    text: getComputedStyle(document.body).color,
    font: getComputedStyle(document.body).fontFamily,
    scrollWidth: document.documentElement.scrollWidth,
    viewport: innerWidth,
  }));
  expect(styles.text).toBe("rgb(10, 51, 23)");
  expect(styles.font).toContain("Inter");
  expect(styles.scrollWidth).toBeLessThanOrEqual(styles.viewport);
});

test("database outage is HTTP 503, not empty; keyboard retry recovers", async () => {
  compose("stop", "postgres");
  const response = await fetch(`${baseURL}/api/quizzes`);
  expect(response.status).toBe(503);
  expect(await response.json()).toEqual({ detail: "Database unavailable" });
  await page.reload();
  await browserExpect(page.getByRole("alert")).toHaveText("Could not load quizzes. Please try again.");
  await browserExpect(page.getByText("No quizzes available.")).toHaveCount(0);
  await page.keyboard.press("Tab");
  await browserExpect(page.getByRole("button", { name: "Retry" })).toBeFocused();
  expect(await page.getByRole("button", { name: "Retry" }).evaluate(
    (element) => getComputedStyle(element).backgroundColor,
  )).toBe("rgb(26, 131, 59)");
  compose("start", "--wait", "postgres");
  await waitForAPI();
  await page.keyboard.press("Enter");
  await browserExpect(page.getByRole("listitem")).toHaveText([
    "Same", "Same", "<script>example</script>",
  ]);
  await browserExpect(page.getByRole("alert")).toHaveCount(0);
});

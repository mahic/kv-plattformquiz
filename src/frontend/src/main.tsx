import { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import { checkHealth } from "./health";
import "./style.css";

function App() {
  const [status, setStatus] = useState<"Checking" | "Healthy" | "Check failed">("Checking");

  useEffect(() => {
    if (status !== "Checking") return;
    checkHealth().then(
      (healthy) => setStatus(healthy ? "Healthy" : "Check failed"),
      () => setStatus("Check failed"),
    );
  }, [status]);

  return (
    <main>
      <h1>Plattformquiz</h1>
      <p role="status">
        Backend health <strong data-status={status}>{status}</strong>
      </p>
      <button type="button" disabled={status === "Checking"} onClick={() => setStatus("Checking")}>
        Check again
      </button>
    </main>
  );
}

const root = document.getElementById("root");
if (!root) throw new Error("Missing application root");
createRoot(root).render(<App />);

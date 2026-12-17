import { Alert, Button, Grid, Heading, List, Paragraph } from "@kv-designsystem/react";
import { useEffect, useState } from "react";
import { getQuizzes, type Quiz } from "./quizzes";

type State =
  | { status: "loading" }
  | { status: "success"; quizzes: Quiz[] }
  | { status: "error" };

export function App() {
  const [state, setState] = useState<State>({ status: "loading" });

  useEffect(() => {
    if (state.status !== "loading") return;
    let active = true;
    getQuizzes().then(
      (quizzes) => { if (active) setState({ status: "success", quizzes }); },
      () => { if (active) setState({ status: "error" }); },
    );
    return () => { active = false; };
  }, [state.status]);

  function retry() {
    setState({ status: "loading" });
  }

  return (
    <Grid asChild gap={6} maxWidth="48rem">
      <main aria-labelledby="page-title">
        <Heading id="page-title" level={1} data-size="xl">Plattformquiz</Heading>
        {state.status === "loading" && <Paragraph role="status">Loading quizzes…</Paragraph>}
        {state.status === "error" && (
          <Grid gap={4} justify="start">
            <Alert role="alert" data-color="danger">Could not load quizzes. Please try again.</Alert>
            <Button type="button" onClick={retry}>Retry</Button>
          </Grid>
        )}
        {state.status === "success" && (
          state.quizzes.length === 0 ? (
            <Paragraph role="status">No quizzes available.</Paragraph>
          ) : (
            <>
              <Paragraph role="status">
                {state.quizzes.length} {state.quizzes.length === 1 ? "quiz" : "quizzes"} available.
              </Paragraph>
              <List.Unordered aria-label="Quizzes">
                {state.quizzes.map((quiz) => <List.Item key={quiz.id}>{quiz.name}</List.Item>)}
              </List.Unordered>
            </>
          )
        )}
      </main>
    </Grid>
  );
}

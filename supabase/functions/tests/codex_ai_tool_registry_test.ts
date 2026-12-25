import { getCodexToolDefinition, validateCodexToolInput } from "../_shared/codex-ai-tool-registry.ts";

Deno.test("sales pipeline summary accepts only non-terminal stages", () => {
  const definition = getCodexToolDefinition("sales.pipeline.summary");
  if (!definition) throw new Error("Sales pipeline summary tool must be registered.");

  for (const stage of ["lead", "qualified", "proposal", "negotiation"]) {
    const result = validateCodexToolInput(definition, { stage, limit: 50 });
    if (!result.ok) throw new Error("Expected open stage to be accepted: " + stage);
  }

  for (const stage of ["won", "lost", "unknown"]) {
    const result = validateCodexToolInput(definition, { stage });
    if (result.ok) throw new Error("Terminal or unknown stage must be rejected: " + stage);
  }
});

Deno.test("sales pipeline summary rejects unknown input fields", () => {
  const definition = getCodexToolDefinition("sales.pipeline.summary");
  if (!definition) throw new Error("Sales pipeline summary tool must be registered.");
  const result = validateCodexToolInput(definition, { stage: "lead", include_closed: true });
  if (result.ok) throw new Error("Unknown tool input fields must be rejected.");
});

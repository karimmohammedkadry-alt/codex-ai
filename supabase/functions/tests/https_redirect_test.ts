import { resolveValidatedRedirect } from "../_shared/https_redirect.ts";

Deno.test("redirect resolution reruns target validation for relative locations", async () => {
  const current = new URL("https://api.example.org/v1/health");
  const validated: string[] = [];
  const result = await resolveValidatedRedirect(current, "../status", async (raw) => {
    validated.push(raw);
    return { url: new URL(raw), addresses: ["93.184.216.34"] };
  }, { sameOrigin: true });
  if (validated.length !== 1 || validated[0] !== "https://api.example.org/status") {
    throw new Error("Redirect target must be passed through validation exactly once.");
  }
  if (result.url.pathname !== "/status") throw new Error("Unexpected resolved redirect URL.");
});

Deno.test("credential-bearing integration redirects reject cross-origin targets before DNS", async () => {
  let validationCalls = 0;
  let rejected = false;
  try {
    await resolveValidatedRedirect(
      new URL("https://api.example.org/health"),
      "https://attacker.example.net/collect",
      async (raw) => { validationCalls++; return { url: new URL(raw) }; },
      { sameOrigin: true },
    );
  } catch { rejected = true; }
  if (!rejected || validationCalls !== 0) {
    throw new Error("Cross-origin redirects must be rejected before target validation.");
  }
});

Deno.test("redirect target DNS policy failures are propagated", async () => {
  let rejected = false;
  try {
    await resolveValidatedRedirect(
      new URL("https://api.example.org/health"),
      "https://rebound.example.org/next",
      async () => {
        // Models a fresh DNS lookup that detects a private/mixed answer set.
        throw new Error("The validated DNS result contains a non-public IP address.");
      },
    );
  } catch (error) {
    rejected = error instanceof Error && error.message.includes("non-public IP");
  }
  if (!rejected) throw new Error("A redirect with an unsafe fresh DNS result must fail closed.");
});

Deno.test("redirect resolution rejects missing locations", async () => {
  let rejected = false;
  try {
    await resolveValidatedRedirect(new URL("https://api.example.org/"), "  ", async (raw) => ({ url: new URL(raw) }));
  } catch { rejected = true; }
  if (!rejected) throw new Error("Empty redirect locations must be rejected.");
});

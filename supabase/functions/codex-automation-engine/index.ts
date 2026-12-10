import "jsr:@supabase/functions-js/edge-runtime.d.ts";

// Automation is executed synchronously by database event triggers.
// This retired endpoint remains as a safe response for stale clients.
Deno.serve(async (_req: Request) => new Response(
  JSON.stringify({ error: "Retired endpoint. CODEX automation runs from database events." }),
  { status: 410, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } },
));

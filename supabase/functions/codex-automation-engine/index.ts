import "jsr:@supabase/functions-js/edge-runtime.d.ts";

Deno.serve(async (_req: Request) => new Response(
  JSON.stringify({
    error: "This endpoint is retired. CODEX automations are processed by database event triggers.",
  }),
  {
    status: 410,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  },
));

/**
 * Structured diagnostic logging for CODEX Edge Functions.
 * Supabase captures console output in the project's function logs.
 * Never pass request bodies, credentials, or raw headers to this helper.
 */
function redactSystemLogValue(value: unknown): string {
  const raw = value instanceof Error ? value.message : String(value ?? "");
  return raw
    .replace(/bearer\s+[A-Za-z0-9._~+/=-]+/gi, "Bearer [REDACTED]")
    .replace(
      /(password|token|secret|api[_-]?key|apikey|authorization|client_secret|code_verifier)\s*[:=]\s*["']?[^"'&\s,}]+/gi,
      "$1=[REDACTED]",
    )
    .replace(
      /([?&](?:access_token|refresh_token|token|api_key|apikey|client_secret|code_verifier|signature|code|state)=)[^&#\s"'<>]+/gi,
      "$1[REDACTED]",
    )
    .replace(/eyJ[a-zA-Z0-9_-]{20,}\.[a-zA-Z0-9_-]{10,}\.[a-zA-Z0-9_-]{10,}/g, "[REDACTED_TOKEN]")
    .slice(0, 800);
}

export function logSystemError(service: string, event: string, error: unknown): void {
  try {
    console.error(JSON.stringify({
      level: "error",
      service,
      event,
      error: redactSystemLogValue(error),
      occurred_at: new Date().toISOString(),
    }));
  } catch {
    // Logging must never replace or interrupt the original failure.
    console.error("[CODEX][ERROR] Structured diagnostic logging failed.");
  }
}

export function logSystemWarning(service: string, event: string, message: string): void {
  try {
    console.warn(JSON.stringify({
      level: "warning",
      service,
      event,
      message: redactSystemLogValue(message),
      occurred_at: new Date().toISOString(),
    }));
  } catch {
    console.warn("[CODEX][WARNING] Structured diagnostic logging failed.");
  }
}

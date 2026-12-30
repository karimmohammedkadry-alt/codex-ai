/**
 * Structured diagnostics for CODEX Edge Functions.
 * Never log exception messages, request bodies, credentials, raw headers, or business/user data.
 */
export function logSystemError(service: string, event: string, error: unknown): void {
  try {
    const errorType = error instanceof Error ? error.name.slice(0, 80) : typeof error;
    console.error(JSON.stringify({ level: "error", service, event, error_type: errorType, occurred_at: new Date().toISOString() }));
  } catch {
    console.error("[CODEX][ERROR] Structured diagnostic logging failed.");
  }
}
export function logSystemWarning(service: string, event: string, _message: string): void {
  try {
    console.warn(JSON.stringify({ level: "warning", service, event, occurred_at: new Date().toISOString() }));
  } catch {
    console.warn("[CODEX][WARNING] Structured diagnostic logging failed.");
  }
}

/**
 * Resolve a redirect only after running the caller's complete URL/DNS policy again.
 * Keeping validation injected makes redirect revalidation deterministic in tests.
 */
export async function resolveValidatedRedirect<T extends { url: URL }>(
  currentUrl: URL,
  location: string,
  validateTarget: (rawUrl: string) => Promise<T>,
  options: { sameOrigin?: boolean } = {},
): Promise<T> {
  if (!location.trim()) throw new Error("Redirect location is required.");
  const nextUrl = new URL(location, currentUrl);
  if (options.sameOrigin && nextUrl.origin !== currentUrl.origin) {
    throw new Error("Cross-origin redirects are blocked to protect API credentials.");
  }
  return await validateTarget(nextUrl.toString());
}

/**
 * Minimal one-shot HTTPS transport that pins the TCP connection to an IP address
 * already resolved and vetted by the caller. TLS hostname verification and SNI
 * continue to use the original DNS hostname.
 *
 * Deliberately supports only bounded HTTP/1.1 response headers. The caller only
 * needs the status and redirect location; the socket is closed without consuming
 * an unbounded response body.
 */
export type PinnedHttpsResult = { status: number; location: string | null };

function encodeBase64(value: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < value.length; i += 0x8000) {
    binary += String.fromCharCode(...value.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

async function writeAll(conn: Deno.Conn, bytes: Uint8Array): Promise<void> {
  let offset = 0;
  while (offset < bytes.length) {
    const written = await conn.write(bytes.subarray(offset));
    if (written <= 0) throw new Error("HTTPS transport write failed");
    offset += written;
  }
}

async function readHeaders(conn: Deno.Conn, timeoutMs: number): Promise<string> {
  const chunks: Uint8Array[] = [];
  let total = 0;
  const delimiter = [13, 10, 13, 10];
  const deadline = Date.now() + timeoutMs;
  while (total <= 16 * 1024) {
    const remaining = deadline - Date.now();
    if (remaining <= 0) throw new Error("HTTPS response timed out");
    const chunk = new Uint8Array(4096);
    const count = await Promise.race([
      conn.read(chunk),
      new Promise<never>((_, reject) => setTimeout(() => reject(new Error("HTTPS response timed out")), remaining)),
    ]);
    if (count === null || count === 0) throw new Error("HTTPS peer closed before response headers");
    const part = chunk.subarray(0, count);
    chunks.push(part);
    total += count;
    const all = new Uint8Array(total);
    let offset = 0;
    for (const item of chunks) { all.set(item, offset); offset += item.length; }
    for (let i = 0; i <= all.length - 4; i++) {
      if (all[i] === delimiter[0] && all[i + 1] === delimiter[1] &&
          all[i + 2] === delimiter[2] && all[i + 3] === delimiter[3]) {
        return new TextDecoder("utf-8", { fatal: true }).decode(all.subarray(0, i));
      }
    }
  }
  throw new Error("HTTPS response headers exceeded 16 KiB");
}

function parseResponseHeaders(raw: string): PinnedHttpsResult {
  const lines = raw.split("\r\n");
  const match = /^HTTP\/1\.[01] ([1-5][0-9]{2})(?: .*)?$/.exec(lines.shift() ?? "");
  if (!match) throw new Error("Invalid HTTPS response status line");
  let location: string | null = null;
  for (const line of lines) {
    if (!line || /^[ \t]/.test(line)) throw new Error("Invalid HTTPS response header");
    const colon = line.indexOf(":");
    if (colon <= 0) throw new Error("Invalid HTTPS response header");
    const name = line.slice(0, colon).trim().toLowerCase();
    const value = line.slice(colon + 1).trim();
    if (/[\r\n\0]/.test(value)) throw new Error("Invalid HTTPS response header value");
    if (name === "location") {
      if (location !== null) throw new Error("Ambiguous HTTPS redirect location");
      location = value;
    }
  }
  return { status: Number(match[1]), location };
}

export async function pinnedHttpsRequest(args: {
  url: URL;
  addresses: string[];
  method: "HEAD" | "POST";
  headers: Headers;
  body?: string;
  timeoutMs: number;
}): Promise<PinnedHttpsResult> {
  if (args.url.protocol !== "https:" || (args.url.port && args.url.port !== "443")) {
    throw new Error("Pinned transport only supports HTTPS port 443");
  }
  if (!args.addresses.length) throw new Error("No vetted destination addresses");
  const hostname = args.url.hostname.replace(/^\[|\]$/g, "");
  const requestTarget = args.url.pathname + args.url.search || "/";
  if (/\r|\n/.test(requestTarget)) throw new Error("Invalid HTTPS request target");

  let lastError: unknown = null;
  for (const address of args.addresses) {
    let raw: Deno.Conn | null = null;
    let tls: Deno.TlsConn | null = null;
    try {
      raw = await Deno.connect({ hostname: address, port: 443, transport: "tcp" });
      tls = await Deno.startTls(raw, { hostname });
      raw = null;
      const headers = new Headers(args.headers);
      headers.delete("host");
      headers.delete("connection");
      headers.delete("content-length");
      headers.set("Host", args.url.host);
      headers.set("Connection", "close");
      if (args.body !== undefined) {
        headers.set("Content-Length", String(new TextEncoder().encode(args.body).length));
      }
      const headerLines = [...headers.entries()].map(([name, value]) => {
        if (!/^[!#$%&'*+.^_`|~0-9A-Za-z-]+$/.test(name) || /[\r\n]/.test(value)) {
          throw new Error("Invalid outbound HTTP header");
        }
        return name + ": " + value;
      });
      const request = args.method + " " + requestTarget + " HTTP/1.1\r\n" +
        headerLines.join("\r\n") + "\r\n\r\n" + (args.body ?? "");
      const operation = (async () => {
        await writeAll(tls!, new TextEncoder().encode(request));
        const rawHeaders = await readHeaders(tls!, args.timeoutMs);
        return parseResponseHeaders(rawHeaders);
      })();
      const timeout = new Promise<never>((_, reject) =>
        setTimeout(() => reject(new Error("HTTPS request timed out")), args.timeoutMs)
      );
      return await Promise.race([operation, timeout]);
    } catch (error) {
      lastError = error;
    } finally {
      try { tls?.close(); } catch { /* already closed */ }
      try { raw?.close(); } catch { /* already closed */ }
    }
  }
  console.error("Pinned HTTPS request failed for all vetted addresses", lastError);
  throw new Error("Unable to connect to the validated HTTPS destination");
}

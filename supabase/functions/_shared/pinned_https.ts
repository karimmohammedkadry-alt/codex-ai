/**
 * One-shot HTTPS over a caller-vetted IP address. TCP connects to the literal
 * address while TLS SNI and certificate verification use the original hostname.
 * Only bounded HTTP/1.1 response headers are parsed; the socket is then closed.
 */
export type PinnedHttpsResult = { status: number; location: string | null };

async function writeAll(conn: Deno.Conn, bytes: Uint8Array): Promise<void> {
  let offset = 0;
  while (offset < bytes.length) {
    const written = await conn.write(bytes.subarray(offset));
    if (written <= 0) throw new Error("HTTPS transport write failed");
    offset += written;
  }
}

async function readHeaders(conn: Deno.Conn): Promise<string> {
  const chunks: Uint8Array[] = [];
  let total = 0;
  while (total <= 16 * 1024) {
    const chunk = new Uint8Array(4096);
    const count = await conn.read(chunk);
    if (count === null || count === 0) throw new Error("HTTPS peer closed before response headers");
    chunks.push(chunk.subarray(0, count));
    total += count;
    const all = new Uint8Array(total);
    let offset = 0;
    for (const part of chunks) { all.set(part, offset); offset += part.length; }
    for (let i = 0; i <= all.length - 4; i++) {
      if (all[i] === 13 && all[i + 1] === 10 && all[i + 2] === 13 && all[i + 3] === 10) {
        if (i > 16 * 1024) throw new Error("HTTPS response headers exceeded 16 KiB");
        return new TextDecoder("utf-8", { fatal: true }).decode(all.subarray(0, i));
      }
    }
  }
  throw new Error("HTTPS response headers exceeded 16 KiB");
}

function parseResponseHeaders(raw: string): PinnedHttpsResult {
  const lines = raw.split("\r\n");
  const match = /^HTTP\/1\.[01] ([1-5][0-9]{2})(?: .*)?$/.exec(lines.shift() ?? "");
  if (!match || Number(match[1]) < 200) throw new Error("Invalid HTTPS response status line");
  let location: string | null = null;
  for (const line of lines) {
    if (!line || /^[ \t]/.test(line)) throw new Error("Invalid HTTPS response header");
    const colon = line.indexOf(":");
    if (colon <= 0) throw new Error("Invalid HTTPS response header");
    const name = line.slice(0, colon).trim().toLowerCase();
    const value = line.slice(colon + 1).trim();
    if (!/^[a-z0-9!#$%&*+.^_|~-]+$/.test(name)) throw new Error("Invalid HTTPS response header name");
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
  // Never retry POST after an ambiguous network failure: the receiver may have acted.
  const candidateAddresses = args.method === "POST" ? args.addresses.slice(0, 1) : args.addresses;
  for (const address of candidateAddresses) {
    let raw: Deno.TcpConn | null = null;
    let tls: Deno.TlsConn | null = null;
    let timeoutId: number | undefined;
    const controller = new AbortController();
    let timedOut = false;
    const closeConnections = () => {
      try { tls?.close(); } catch { /* already closed */ }
      try { raw?.close(); } catch { /* already closed */ }
      tls = null;
      raw = null;
    };
    try {
      const attempt = (async () => {
        const connected = await Deno.connect({
          hostname: address.includes(":") ? `[${address}]` : address,
          port: 443,
          transport: "tcp",
          signal: controller.signal,
        });
        raw = connected;
        if (timedOut) {
          closeConnections();
          throw new Error("HTTPS request timed out");
        }
        const secure = await Deno.startTls(connected, { hostname });
        tls = secure;
        raw = null; // startTls consumes the TCP connection.
        if (timedOut) {
          closeConnections();
          throw new Error("HTTPS request timed out");
        }
        const outbound = new Headers(args.headers);
        outbound.delete("host");
        outbound.delete("connection");
        outbound.delete("content-length");
        if (args.body !== undefined) {
          outbound.set("Content-Length", String(new TextEncoder().encode(args.body).length));
        }
        const headerLines = [`Host: ${args.url.host}`, "Connection: close", ...[...outbound.entries()].map(([name, value]) => {
          if (!/^[!#$%&'*+.^_`|~0-9A-Za-z-]+$/.test(name) || /[\\r\\n]/.test(value)) {
            throw new Error("Invalid outbound HTTP header");
          }
          return name + ": " + value;
        })];
        const request = args.method + " " + requestTarget + " HTTP/1.1\\r\\n" +
          headerLines.join("\\r\\n") + "\\r\\n\\r\\n" + (args.body ?? "");
        await writeAll(secure, new TextEncoder().encode(request));
        return parseResponseHeaders(await readHeaders(secure));
      })();
      // Abort connect and close active sockets on timeout. The settlement
      // handler also closes sockets that become available after the timeout.
      attempt.then(closeConnections, closeConnections);
      const timeout = new Promise<never>((_, reject) => {
        timeoutId = setTimeout(() => {
          timedOut = true;
          controller.abort();
          closeConnections();
          reject(new Error("HTTPS request timed out"));
        }, args.timeoutMs);
      });
      return await Promise.race([attempt, timeout]);
    } catch (error) {
      lastError = error;
    } finally {
      if (timeoutId !== undefined) clearTimeout(timeoutId);
      try { tls?.close(); } catch { /* already closed */ }
      try { raw?.close(); } catch { /* already closed */ }
    }
  }
  console.error("Pinned HTTPS request failed for all vetted addresses", lastError);
  throw new Error("Unable to connect to the validated HTTPS destination");
}

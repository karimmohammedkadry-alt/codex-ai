function parseIpv4(value: string): number[] | null {
  const parts = value.split(".");
  if (parts.length !== 4) return null;
  const octets = parts.map((part) => {
    if (!/^(0|[1-9][0-9]{0,2})$/.test(part)) return -1;
    return Number(part);
  });
  return octets.every((part) => part >= 0 && part <= 255) ? octets : null;
}

function parseIpv6(value: string): number[] | null {
  if (!value.includes(":") || value.includes("%")) return null;
  let input = value.toLowerCase();
  if (input.includes(".")) {
    const split = input.lastIndexOf(":");
    if (split < 0) return null;
    const ipv4 = parseIpv4(input.slice(split + 1));
    if (!ipv4) return null;
    const high = ((ipv4[0] << 8) | ipv4[1]).toString(16);
    const low = ((ipv4[2] << 8) | ipv4[3]).toString(16);
    input = input.slice(0, split + 1) + high + ":" + low;
  }

  if ((input.match(/::/g) ?? []).length > 1) return null;
  const compressed = input.includes("::");
  const halves = compressed ? input.split("::") : [input];
  if (halves.length > 2) return null;
  const left = halves[0] ? halves[0].split(":") : [];
  const right = compressed && halves[1] ? halves[1].split(":") : [];
  const parseGroups = (groups: string[]): number[] | null => {
    const result: number[] = [];
    for (const group of groups) {
      if (!/^[0-9a-f]{1,4}$/.test(group)) return null;
      result.push(Number.parseInt(group, 16));
    }
    return result;
  };
  const a = parseGroups(left);
  const b = parseGroups(right);
  if (!a || !b) return null;
  const missing = 8 - a.length - b.length;
  if ((!compressed && missing !== 0) || (compressed && missing < 1)) return null;
  return [...a, ...Array(compressed ? missing : 0).fill(0), ...b];
}

function isPublicIpv4(octets: number[]): boolean {
  const [a, b, c] = octets;
  return !(
    a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 0 && c <= 2) ||
    (a === 192 && b === 88 && c === 99) ||
    (a === 192 && b === 168) ||
    (a === 198 && (b === 18 || b === 19)) ||
    (a === 198 && b === 51 && c === 100) ||
    (a === 203 && b === 0 && c === 113)
  );
}

export function isPublicIpAddress(ip: string): boolean {
  const value = ip.trim().replace(/^\[([\s\S]*)\]$/, "$1");
  if (!value || ip !== ip.trim()) return false;

  if (!value.includes(":")) {
    const ipv4 = parseIpv4(value);
    return ipv4 !== null && isPublicIpv4(ipv4);
  }

  const groups = parseIpv6(value);
  if (!groups) return false;

  // IPv4-mapped IPv6 must inherit the embedded IPv4 address classification.
  const mapped = groups.slice(0, 5).every((group) => group === 0) &&
    groups[5] === 0xffff;
  if (mapped) return isPublicIpv4([
    groups[6] >> 8, groups[6] & 0xff, groups[7] >> 8, groups[7] & 0xff,
  ]);

  // Accept only global-unicast space (2000::/3), then exclude special-purpose
  // allocations that are not globally reachable or are reserved for transition/docs.
  const first = groups[0];
  if (first < 0x2000 || first > 0x3fff) return false;
  if (groups[0] === 0x2001 && groups[1] <= 0x01ff) {
    // IANA marks most of 2001::/23 non-global, with a small set of
    // explicitly globally reachable anycast/service allocations.
    const isGlobalException =
      (groups[1] === 0x0001 && groups[2] === 0x0000 &&
        groups[3] === 0x0000 && groups[4] === 0x0000 &&
        groups[5] === 0x0000 && groups[6] === 0x0000 &&
        (groups[7] === 0x0001 || groups[7] === 0x0002 || groups[7] === 0x0003)) ||
      (groups[1] === 0x0003) ||
      (groups[1] === 0x0004 && groups[2] === 0x0112) ||
      (groups[1] === 0x0020) ||
      (groups[1] === 0x0030);
    if (!isGlobalException) return false;
  }
  if (groups[0] === 0x2001 && groups[1] === 0x0db8) return false; // documentation
  if (groups[0] === 0x2002) return false; // 6to4
  if (groups[0] === 0x3fff && (groups[1] & 0xf000) === 0) return false; // 3fff::/20
  return true;
}
/**
 * Close the active TLS socket, or the raw TCP socket if TLS was not established.
 * Exported to keep the resource-cleanup contract independently testable.
 */
export function closePinnedConnection(
  tls: { close(): void } | null,
  tcp: { close(): void } | null,
): void {
  try {
    if (tls) tls.close();
    else tcp?.close();
  } catch {
    // A timeout callback may already have closed the same connection.
  }
}

function findHeaderEnd(bytes: Uint8Array, length: number): number {
  for (let index = 0; index <= length - 4; index++) {
    if (
      bytes[index] === 13 && bytes[index + 1] === 10 &&
      bytes[index + 2] === 13 && bytes[index + 3] === 10
    ) return index;
  }
  return -1;
}

async function writeAll(conn: Deno.Conn, bytes: Uint8Array): Promise<void> {
  let offset = 0;
  while (offset < bytes.length) {
    const written = await conn.write(bytes.subarray(offset));
    if (written <= 0) throw new Error("The pinned HTTPS connection closed while writing.");
    offset += written;
  }
}

async function bodyBytes(body: BodyInit | null | undefined): Promise<Uint8Array | null> {
  if (body === null || body === undefined) return null;
  if (typeof body === "string") return new TextEncoder().encode(body);
  if (body instanceof URLSearchParams) return new TextEncoder().encode(body.toString());
  if (body instanceof Blob) return new Uint8Array(await body.arrayBuffer());
  if (body instanceof ArrayBuffer) return new Uint8Array(body);
  if (ArrayBuffer.isView(body)) {
    return new Uint8Array(body.buffer, body.byteOffset, body.byteLength);
  }
  throw new Error("This integration check uses an unsupported request body type.");
}

export async function pinnedHttpsRequest(
  url: URL,
  resolvedAddresses: string[],
  init: RequestInit = {},
  timeoutMs = 9000,
): Promise<Response> {
  if (url.protocol !== "https:" || (url.port && url.port !== "443")) {
    throw new Error("Pinned requests support HTTPS on port 443 only.");
  }
  if (
    !resolvedAddresses.length ||
    resolvedAddresses.some((address) => !isPublicIpAddress(address))
  ) {
    throw new Error("The validated DNS result contains a non-public IP address.");
  }

  const method = (init.method ?? "GET").toUpperCase();
  if (!/^[A-Z]+$/.test(method)) throw new Error("Unsupported HTTP method.");
  const headers = new Headers(init.headers);
  const body = await bodyBytes(init.body);
  for (const name of [
    "host", "content-length", "transfer-encoding", "connection",
    "proxy-authorization", "proxy-connection", "expect", "upgrade",
    "keep-alive", "te", "trailer",
  ]) headers.delete(name);

  const requestHeaders = [
    "Host: " + url.host,
    "Connection: close",
    "Accept-Encoding: identity",
  ];
  headers.forEach((value, name) => requestHeaders.push(name + ": " + value));
  if (body !== null) requestHeaders.push("Content-Length: " + body.length);

  const requestText = method + " " + (url.pathname || "/") + url.search + " HTTP/1.1\r\n" +
    requestHeaders.join("\r\n") + "\r\n\r\n";
  const encodedHeaders = new TextEncoder().encode(requestText);
  const request = new Uint8Array(encodedHeaders.length + (body?.length ?? 0));
  request.set(encodedHeaders, 0);
  if (body) request.set(body, encodedHeaders.length);

  let lastError: unknown = new Error("No validated address was reachable.");
  for (const address of resolvedAddresses) {
    let tcp: Deno.TcpConn | null = null;
    let tls: Deno.TlsConn | null = null;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let timedOut = false;
    try {
      tcp = await Deno.connect({
        hostname: address,
        port: 443,
        transport: "tcp",
        signal: AbortSignal.timeout(timeoutMs),
      }) as Deno.TcpConn;
      const handshakeTimeout = new Promise<never>((_, reject) => {
        timer = setTimeout(() => {
          timedOut = true;
          tcp?.close();
          reject(new Error("Pinned HTTPS TLS handshake timed out."));
        }, timeoutMs);
      });
      tls = await Promise.race([
        Deno.startTls(tcp, { hostname: url.hostname }),
        handshakeTimeout,
      ]);
      if (timer !== undefined) clearTimeout(timer);
      timer = setTimeout(() => {
        timedOut = true;
        tls?.close();
      }, timeoutMs);

      await writeAll(tls, request);
      const buffer = new Uint8Array(64 * 1024);
      let length = 0;
      let headerEnd = -1;
      while (headerEnd < 0 && length < buffer.length) {
        const count = await tls.read(buffer.subarray(length));
        if (count === null) throw new Error("The upstream closed before returning HTTP headers.");
        length += count;
        headerEnd = findHeaderEnd(buffer, length);
      }
      if (timedOut) throw new Error("Pinned HTTPS request timed out.");
      if (headerEnd < 0) throw new Error("The upstream HTTP headers exceeded the 64 KiB limit.");

      const headerText = new TextDecoder().decode(buffer.subarray(0, headerEnd));
      const lines = headerText.split("\r\n");
      const statusMatch = lines.shift()?.match(/^HTTP\/1\.[01]\s+(\d{3})(?:\s+(.*))?$/);
      if (!statusMatch) throw new Error("The upstream returned an invalid HTTP status line.");
      const status = Number(statusMatch[1]);
      if (status < 200 || status > 599) throw new Error("Interim and protocol-switching responses are not supported.");

      const responseHeaders = new Headers();
      for (const line of lines) {
        const separator = line.indexOf(":");
        if (separator <= 0) continue;
        responseHeaders.append(line.slice(0, separator).trim(), line.slice(separator + 1).trim());
      }
      return new Response(null, {
        status,
        statusText: statusMatch[2] ?? "",
        headers: responseHeaders,
      });
    } catch (error) {
      lastError = error;
      if (timedOut) throw error;
    } finally {
      if (timer !== undefined) clearTimeout(timer);
      closePinnedConnection(tls, tcp);
    }
  }
  throw lastError instanceof Error ? lastError : new Error("Pinned HTTPS request failed.");
}

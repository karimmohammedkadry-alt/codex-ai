/**
 * Strict public-address validation for DNS answers used by outbound HTTPS checks.
 * Only globally routable IPv4 and global-unicast IPv6 addresses are accepted.
 */
function parseIpv4(value: string): number[] | null {
  if (!/^\d{1,3}(?:\.\d{1,3}){3}$/.test(value)) return null;
  const octets = value.split(".");
  if (octets.some((octet) => octet.length > 1 && octet.startsWith("0"))) return null;
  const parts = octets.map(Number);
  if (parts.some((part) => !Number.isInteger(part) || part < 0 || part > 255)) return null;
  return parts;
}

function parseIpv6(value: string): number[] | null {
  if (!value || value.includes("%") || value.indexOf("::") !== value.lastIndexOf("::")) return null;
  let input = value.toLowerCase();
  if (input.includes(".")) {
    const lastColon = input.lastIndexOf(":");
    if (lastColon < 0) return null;
    const ipv4 = parseIpv4(input.slice(lastColon + 1));
    if (!ipv4) return null;
    const high = ((ipv4[0] << 8) | ipv4[1]).toString(16);
    const low = ((ipv4[2] << 8) | ipv4[3]).toString(16);
    input = input.slice(0, lastColon + 1) + high + ":" + low;
  }
  const compressed = input.includes("::");
  const halves = compressed ? input.split("::") : [input];
  if (halves.length > 2) return null;
  const parseHalf = (half: string): number[] | null => {
    if (!half) return [];
    const groups = half.split(":");
    if (groups.some((group) => !/^[0-9a-f]{1,4}$/.test(group))) return null;
    return groups.map((group) => Number.parseInt(group, 16));
  };
  const left = parseHalf(halves[0]);
  const right = compressed ? parseHalf(halves[1]) : [];
  if (!left || !right) return null;
  const missing = 8 - left.length - right.length;
  if (compressed ? missing < 1 : missing !== 0) return null;
  return [...left, ...Array(compressed ? missing : 0).fill(0), ...right];
}

function isPublicIpv4(ip: string): boolean {
  const p = parseIpv4(ip);
  if (!p) return false;
  const [a, b, c] = p;
  return !(
    a === 0 || a === 10 || a === 127 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 0 && (c === 0 || c === 2)) ||
    (a === 192 && b === 168) ||
    (a === 192 && b === 88 && c === 99) ||
    (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
    (a === 203 && b === 0 && c === 113) ||
    a >= 224
  );
}

function isPublicIpv6(ip: string): boolean {
  const words = parseIpv6(ip);
  if (!words) return false;
  const [first, second] = words;
  if (first < 0x2000 || first > 0x3fff) return false; // Not 2000::/3 global unicast.
  if (first === 0x2001 && second <= 0x01ff) return false; // IETF protocol assignments, 2001::/23.
  if (first === 0x2001 && second === 0x0db8) return false; // Documentation, 2001:db8::/32.
  if (first === 0x2002) return false; // 6to4 transition, 2002::/16.
  if (first === 0x3fff && (second & 0xf000) === 0) return false; // Documentation, 3fff::/20.
  return true;
}

export function isPublicIpAddress(ip: string): boolean {
  if (typeof ip !== "string" || ip.length === 0 || ip !== ip.trim()) return false;
  return ip.includes(":") ? isPublicIpv6(ip) : isPublicIpv4(ip);
}

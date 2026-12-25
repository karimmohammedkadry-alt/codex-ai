import { closePinnedConnection, isPublicIpAddress, pinnedHttpsRequest } from "../_shared/pinned_https.ts";

Deno.test("public address filter rejects non-public IPv4 and IPv6 ranges", () => {
  for (const address of [
    "0.0.0.0", "10.0.0.1", "127.0.0.1", "169.254.1.1", "172.16.0.1",
    "192.168.1.1", "100.64.0.1", "198.18.0.1", "192.0.2.1",
    "198.51.100.1", "203.0.113.1", "224.0.0.1", "240.0.0.1",
    "255.255.255.255", "192.88.99.1", "192.0.0.8",
    "::", "::1", "fc00::1", "fd00::1", "fe80::1", "ff02::1",
    "2001:db8::1", "2001:0::1", "2001:2::1", "2001:10::1",
    "2001:1:0:0:0:0:1:1",
    "2002:c000:0201::", "3fff::1", "::ffff:127.0.0.1",
    "::ffff:10.0.0.1", "not-an-ip", "2001:4860:4860::8888:garbage",
    "1.2.3", "256.1.1.1", "01.2.3.4", "fe80::1%eth0", "[2001:db8::1",
  ]) {
    if (isPublicIpAddress(address)) {
      throw new Error("Expected a non-public or malformed address to be rejected: " + address);
    }
  }
});

Deno.test("public address filter accepts representative global-unicast addresses", () => {
  for (const address of [
    "1.1.1.1", "8.8.8.8", "93.184.216.34",
    "2001:4860:4860::8888", "2606:4700:4700::1111",
    "2001:1::1", "2001:1::2", "2001:1::3", "2001:3::1", "2001:4:112::1", "2001:20::1", "2001:30::1",
    "[2606:4700:4700::1001]",
  ]) {
    if (!isPublicIpAddress(address)) {
      throw new Error("Expected a public address to be accepted: " + address);
    }
  }
});

Deno.test("pinned HTTPS rejects a mixed public and private DNS answer set", async () => {
  let rejected = false;
  try {
    await pinnedHttpsRequest(
      new URL("https://invalid.test/"),
      ["93.184.216.34", "127.0.0.1"],
      { method: "HEAD" },
      100,
    );
  } catch {
    rejected = true;
  }
  if (!rejected) throw new Error("A mixed public/private DNS answer set must be rejected.");
});

Deno.test("pinned connection cleanup closes the TLS connection when established", () => {
  let tlsClosed = 0;
  let tcpClosed = 0;
  closePinnedConnection(
    { close: () => { tlsClosed++; } },
    { close: () => { tcpClosed++; } },
  );
  if (tlsClosed !== 1 || tcpClosed !== 0) {
    throw new Error("Established TLS connections must close exactly once through the TLS handle.");
  }
});

Deno.test("pinned connection cleanup closes raw TCP when TLS setup did not complete", () => {
  let tcpClosed = 0;
  closePinnedConnection(null, { close: () => { tcpClosed++; } });
  if (tcpClosed !== 1) {
    throw new Error("Raw TCP must close when TLS was never established.");
  }
});

Deno.test("pinned connection cleanup tolerates a socket already closed by timeout", () => {
  let closeCalls = 0;
  closePinnedConnection(
    { close: () => { closeCalls++; throw new Error("connection already closed"); } },
    { close: () => { throw new Error("TCP should not be closed separately after TLS setup"); } },
  );
  if (closeCalls !== 1) throw new Error("Cleanup should attempt one TLS close and tolerate prior closure.");
});

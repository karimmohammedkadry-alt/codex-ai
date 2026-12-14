import { isPublicIpAddress } from "./public_ip.ts";

Deno.test("public IPv4 and IPv6 addresses are accepted", () => {
  for (const ip of ["1.1.1.1", "8.8.8.8", "93.184.216.34", "2001:4860:4860::8888", "2606:4700:4700::1111"]) {
    if (!isPublicIpAddress(ip)) throw new Error("Expected public address to pass: " + ip);
  }
});
Deno.test("private, reserved and special-use IPv4 addresses are rejected", () => {
  for (const ip of ["0.0.0.0", "10.0.0.1", "127.0.0.1", "169.254.1.1", "172.16.0.1", "192.0.0.1", "192.0.2.1", "192.168.1.1", "198.51.100.1", "203.0.113.1", "100.64.0.1", "224.0.0.1", "240.0.0.1"]) {
    if (isPublicIpAddress(ip)) throw new Error("Expected non-public address to fail: " + ip);
  }
});
Deno.test("compressed and special-use IPv6 addresses are handled correctly", () => {
  for (const ip of ["::", "::1", "::ffff:192.0.2.1", "fc00::1", "fd12::1", "fe80::1", "ff02::1", "2001::1", "2001:db8::1", "2002::1", "3fff::1", "2001:20::1", "2001:4:112::1", "2001:0:ffff::1", "001.002.003.004"]) {
    if (isPublicIpAddress(ip)) throw new Error("Expected non-public IPv6 address to fail: " + ip);
  }
  for (const ip of ["2001:4860::1", "2606:4700::1", "2001:db9::1"]) {
    if (!isPublicIpAddress(ip)) throw new Error("Expected public IPv6 address to pass: " + ip);
  }
});
Deno.test("malformed IPv6 and scoped addresses are rejected", () => {
  for (const ip of ["2001:::1", "2001:gggg::1", "2001:4860::1%eth0", "1:2:3:4:5:6:7:8:9"]) {
    if (isPublicIpAddress(ip)) throw new Error("Expected malformed address to fail: " + ip);
  }
});

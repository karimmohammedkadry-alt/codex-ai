import { readJsonObject } from "./request.ts";

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

async function expectReject(
  operation: () => Promise<unknown>,
  predicate: (error: unknown) => boolean,
  message: string,
): Promise<void> {
  try {
    await operation();
  } catch (error) {
    assert(predicate(error), message);
    return;
  }
  throw new Error(message);
}

Deno.test("readJsonObject parses a JSON object", async () => {
  const request = new Request("https://example.test", {
    method: "POST",
    body: JSON.stringify({ prompt: "hello", enabled: true }),
  });
  const result = await readJsonObject(request, 128);
  assert(result.prompt === "hello" && result.enabled === true, "Expected parsed object fields");
});

Deno.test("readJsonObject treats an empty body as an empty object", async () => {
  const result = await readJsonObject(new Request("https://example.test", { method: "POST" }), 16);
  assert(Object.keys(result).length === 0, "Expected an empty object");
});

Deno.test("readJsonObject rejects malformed JSON", async () => {
  const request = new Request("https://example.test", { method: "POST", body: "{broken" });
  await expectReject(
    () => readJsonObject(request, 128),
    (error) => error instanceof SyntaxError,
    "Expected malformed JSON to throw SyntaxError",
  );
});

Deno.test("readJsonObject rejects arrays and primitive JSON values", async () => {
  for (const body of ["[]", "null", "42", '"text"']) {
    const request = new Request("https://example.test", { method: "POST", body });
    await expectReject(
      () => readJsonObject(request, 128),
      (error) => error instanceof TypeError,
      `Expected non-object JSON to be rejected: ${body}`,
    );
  }
});

Deno.test("readJsonObject rejects a declared body larger than the limit", async () => {
  const request = new Request("https://example.test", {
    method: "POST",
    headers: { "Content-Length": "129" },
    body: "{}",
  });
  await expectReject(
    () => readJsonObject(request, 128),
    (error) => error instanceof RangeError,
    "Expected oversized Content-Length to throw RangeError",
  );
});

Deno.test("readJsonObject rejects an invalid Content-Length", async () => {
  const request = new Request("https://example.test", {
    method: "POST",
    headers: { "Content-Length": "12x" },
    body: "{}",
  });
  await expectReject(
    () => readJsonObject(request, 128),
    (error) => error instanceof TypeError,
    "Expected invalid Content-Length to throw TypeError",
  );
});

Deno.test("readJsonObject enforces the limit while streaming the body", async () => {
  const encoder = new TextEncoder();
  const chunks = [encoder.encode('{"value":"'), encoder.encode("x".repeat(64)), encoder.encode('"}')];
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(chunk);
      controller.close();
    },
  });
  const request = new Request("https://example.test", { method: "POST", body });
  await expectReject(
    () => readJsonObject(request, 32),
    (error) => error instanceof RangeError,
    "Expected streamed body overflow to throw RangeError",
  );
});

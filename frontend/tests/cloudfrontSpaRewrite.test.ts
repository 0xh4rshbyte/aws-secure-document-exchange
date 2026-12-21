import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { runInNewContext } from "node:vm";
import { describe, expect, it } from "vitest";

interface CloudFrontRequest {
  uri: string;
  querystring?: Record<string, unknown>;
  headers?: Record<string, unknown>;
}

interface CloudFrontEvent {
  request: CloudFrontRequest;
}

type CloudFrontHandler = (
  event: CloudFrontEvent,
) => CloudFrontRequest;

const source = readFileSync(
  resolve(
    process.cwd(),
    "../terraform/environments/dev/workloads/frontend-spa-rewrite.js",
  ),
  "utf-8",
);

const sandbox: Record<string, unknown> = {};

runInNewContext(
  `${source}\nglobalThis.__cloudfrontHandler = handler;`,
  sandbox,
);

const handler = sandbox.__cloudfrontHandler as CloudFrontHandler;

describe("CloudFront SPA rewrite function", () => {
  it.each([
    ["/", "/index.html"],
    ["/login", "/index.html"],
    ["/signup", "/index.html"],
    ["/auth/callback", "/index.html"],
    ["/invitations/accept", "/index.html"],
    ["/documents", "/index.html"],
    ["/submissions/123", "/index.html"],
    ["/submissions/123/documents", "/index.html"],
  ])("rewrites %s to %s", (uri, expected) => {
    const result = handler({ request: { uri } });

    expect(result.uri).toBe(expected);
  });

  it.each([
    "/favicon.svg",
    "/assets/app.js",
    "/assets/styles.css",
    "/some/path.js",
  ])("preserves asset URI %s", (uri) => {
    const result = handler({ request: { uri } });

    expect(result.uri).toBe(uri);
  });

  it("preserves query strings and other request properties", () => {
    const request: CloudFrontRequest = {
      uri: "/documents",
      querystring: { page: { value: "2" } },
      headers: { host: { value: "example.cloudfront.net" } },
    };

    const result = handler({ request });

    expect(result.uri).toBe("/index.html");
    expect(result.querystring).toEqual(request.querystring);
    expect(result.headers).toEqual(request.headers);
  });

  it("rewrites extensionless API paths to the SPA shell", () => {
    const result = handler({
      request: { uri: "/api/v1/submissions" },
    });

    // Documents current behavior: the function rewrites this path.
    expect(result.uri).toBe("/index.html");
  });
});

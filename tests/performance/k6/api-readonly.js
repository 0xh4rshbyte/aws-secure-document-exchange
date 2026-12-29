import http from "k6/http";
import { check } from "k6";
import { Counter } from "k6/metrics";

const profile = (__ENV.K6_PROFILE || "smoke").toLowerCase();

const profiles = {
  smoke: {
    scenarios: {
      smoke: {
        executor: "per-vu-iterations",
        vus: 1,
        iterations: 5,
        maxDuration: "30s",
      },
    },
  },
  baseline: {
    scenarios: {
      baseline: {
        executor: "constant-arrival-rate",
        rate: 1,
        timeUnit: "1s",
        duration: "30s",
        preAllocatedVUs: 1,
        maxVUs: 2,
      },
    },
  },
  load: {
    scenarios: {
      controlled_load: {
        executor: "constant-arrival-rate",
        rate: 3,
        timeUnit: "1s",
        duration: "60s",
        preAllocatedVUs: 2,
        maxVUs: 4,
      },
    },
  },
};

if (!Object.hasOwn(profiles, profile)) {
  throw new Error("K6_PROFILE must be smoke, baseline, or load.");
}

export const options = {
  ...profiles[profile],
  thresholds: {
    http_req_failed: ["rate<0.01"],
    checks: ["rate>0.99"],
    http_req_duration: ["p(95)<2000"],
  },
};

const failures = new Counter("api_test_failures");

export function setup() {
  const baseURL = (__ENV.K6_BASE_URL || "").replace(/\/+$/, "");
  const token = __ENV.K6_BEARER_TOKEN || "";

  if (!baseURL || !token) {
    throw new Error("K6_BASE_URL and K6_BEARER_TOKEN are required.");
  }

  return { baseURL, token };
}

export default function (data) {
  const response = http.get(`${data.baseURL}/tenants`, {
    headers: {
      Authorization: `Bearer ${data.token}`,
      Accept: "application/json",
    },
    tags: {
      endpoint: "GET /tenants",
      profile,
    },
    timeout: "10s",
  });

  const passed = check(response, {
    "HTTP 200": (r) => r.status === 200,
    "JSON response": (r) =>
      (r.headers["Content-Type"] || "").includes("application/json"),
  });

  if (!passed) {
    failures.add(1);
  }
}

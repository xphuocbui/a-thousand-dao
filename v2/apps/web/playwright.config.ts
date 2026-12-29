import { defineConfig } from "@playwright/test";

const useSwiftShader = Boolean(
  process.env["CI"] || process.env["TTD_PW_SWIFTSHADER"] === "1",
);

export default defineConfig({
  testDir: "./tests",
  testMatch: "**/*.spec.ts",
  testIgnore: ["**/*.test.ts"],
  timeout: 60_000,
  retries: 0,
  workers: 1,
  reporter: "list",
  use: {
    baseURL: "http://127.0.0.1:4173",
    viewport: { width: 1280, height: 720 },
    headless: true,
    ...(useSwiftShader ? {} : { channel: "chromium" }),
    launchOptions: {
      args: [
        "--headless=new",
        ...(useSwiftShader
          ? [
              "--enable-unsafe-swiftshader",
              "--use-gl=angle",
              "--use-angle=swiftshader-webgl",
            ]
          : ["--use-gl=angle", "--use-angle=d3d11"]),
        "--js-flags=--expose-gc",
      ],
    },
  },
  webServer: {
    command: "pnpm exec vite --port 4173 --strictPort",
    url: "http://127.0.0.1:4173",
    reuseExistingServer: !process.env["CI"],
    timeout: 30_000,
  },
});

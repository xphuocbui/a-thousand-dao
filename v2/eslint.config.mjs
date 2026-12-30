import js from "@eslint/js";
import tseslint from "typescript-eslint";

const BANNED_SYNTAX = [
  {
    selector:
      "CallExpression[callee.type='MemberExpression'][callee.object.name='ipcRenderer'][callee.property.name='sendSync']",
    message:
      "ipcRenderer.sendSync is banned. Use async ipcRenderer.invoke or MessagePort messaging.",
  },
  {
    selector:
      "CallExpression[callee.type='MemberExpression'][callee.property.name='sendSync']",
    message: "sendSync is banned across v2. Use async IPC or MessagePort.",
  },
  {
    selector: "TSAsExpression[typeAnnotation.type='TSAnyKeyword']",
    message: "Bans `as any`. Use explicit types or runtime type guards.",
  },
  {
    selector:
      "TSAsExpression[expression.type='TSAsExpression'][expression.typeAnnotation.type='TSUnknownKeyword']",
    message:
      "Bans `as unknown as`. Use explicit types or runtime type guards.",
  },
  {
    selector: "JSXAttribute[name.name='dangerouslySetInnerHTML']",
    message: "dangerouslySetInnerHTML is banned; use safe React markup nodes (parseMarkup).",
  },
  {
    selector:
      "AssignmentExpression[left.type='MemberExpression'][left.property.name='innerHTML']",
    message: "Direct .innerHTML assignment is banned; use textContent or React elements.",
  },
];

const BANNED_TEST_SLEEP_SYNTAX = [
  {
    selector:
      "CallExpression[callee.type='MemberExpression'][callee.property.name='waitForTimeout']",
    message:
      "page.waitForTimeout() sleeps are banned in Playwright specs. Use deterministic condition waits (expect/waitForFunction/waitForRenderSettle).",
  },
];

const BANNED_THREE_ALLOC_SYNTAX = [
  {
    selector:
      "NewExpression[callee.type='MemberExpression'][callee.object.name='THREE'][callee.property.name='BufferGeometry']",
    message:
      "Use ResourceScope.createBufferGeometry() from src/render/resource_scope.ts.",
  },
  {
    selector:
      "NewExpression[callee.type='MemberExpression'][callee.object.name='THREE'][callee.property.name='ShaderMaterial']",
    message:
      "Use ResourceScope.createShaderMaterial() from src/render/resource_scope.ts.",
  },
  {
    selector:
      "NewExpression[callee.type='MemberExpression'][callee.object.name='THREE'][callee.property.name='MeshBasicMaterial']",
    message:
      "Use ResourceScope.createMeshBasicMaterial() from src/render/resource_scope.ts.",
  },
  {
    selector:
      "NewExpression[callee.type='MemberExpression'][callee.object.name='THREE'][callee.property.name='Texture']",
    message:
      "Use ResourceScope.createTexture() from src/render/resource_scope.ts.",
  },
  {
    selector:
      "NewExpression[callee.type='MemberExpression'][callee.object.name='THREE'][callee.property.name='WebGLRenderTarget']",
    message:
      "Use ResourceScope.createRenderTarget() from src/render/resource_scope.ts.",
  },
  {
    selector:
      "NewExpression[callee.type='Identifier'][callee.name=/^(BufferGeometry|ShaderMaterial|MeshBasicMaterial|Texture|WebGLRenderTarget)$/]",
    message:
      "Allocate Three.js GPU resources only via ResourceScope helpers in src/render/resource_scope.ts.",
  },
];

export default tseslint.config(
  {
    ignores: [
      "**/node_modules/**",
      "**/dist/**",
      "**/.targets/**",
      "**/target/**",
      "**/playwright-report/**",
      "**/test-results/**",
      "packages/bridge-types/src/generated/**",
      "edge/sim-wasm/pkg/**",
      "tools/qa/**",
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ["**/*.{ts,tsx,mts,cts}"],
    rules: {
      "no-eval": "error",
      "no-debugger": "error",
      "@typescript-eslint/no-explicit-any": "error",
      "@typescript-eslint/ban-ts-comment": [
        "error",
        {
          "ts-ignore": true,
          "ts-nocheck": true,
          "ts-check": false,
          "ts-expect-error": "allow-with-description",
        },
      ],
      "@typescript-eslint/no-unused-vars": [
        "error",
        { argsIgnorePattern: "^_", varsIgnorePattern: "^_" },
      ],
      "no-restricted-imports": [
        "error",
        {
          paths: [
            {
              name: "three/tsl",
              message: "TSL is banned; use WebGLRenderer + GLSL only.",
            },
            {
              name: "three/webgpu",
              message: "WebGPURenderer is banned; use WebGLRenderer only.",
            },
          ],
        },
      ],
      "no-restricted-syntax": [
        "error",
        ...BANNED_SYNTAX,
        ...BANNED_THREE_ALLOC_SYNTAX,
      ],
    },
  },
  {
    files: ["**/src/render/resource_scope.ts"],
    rules: {
      "no-restricted-syntax": ["error", ...BANNED_SYNTAX],
    },
  },
  {
    files: ["apps/web/src/render/**/*.{ts,tsx}"],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          paths: [
            {
              name: "react",
              message: "src/render/ must remain pure Three.js with zero React imports.",
            },
            {
              name: "react-dom",
              message: "src/render/ must remain pure Three.js with zero React imports.",
            },
            {
              name: "three/tsl",
              message: "TSL is banned; use WebGLRenderer + GLSL only.",
            },
            {
              name: "three/webgpu",
              message: "WebGPURenderer is banned; use WebGLRenderer only.",
            },
          ],
        },
      ],
    },
  },
  {
    files: ["apps/web/src/ui/**/*.{ts,tsx}"],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          paths: [
            {
              name: "three",
              message: "src/ui/ must not import three directly.",
            },
            {
              name: "three/tsl",
              message: "TSL is banned; use WebGLRenderer + GLSL only.",
            },
            {
              name: "three/webgpu",
              message: "WebGPURenderer is banned; use WebGLRenderer only.",
            },
          ],
        },
      ],
    },
  },
  {
    files: ["apps/web/tests/**/*.{ts,tsx,mts,cts}"],
    rules: {
      "no-restricted-syntax": [
        "error",
        ...BANNED_SYNTAX,
        ...BANNED_THREE_ALLOC_SYNTAX,
        ...BANNED_TEST_SLEEP_SYNTAX,
      ],
    },
  },
  {
    files: ["apps/desktop/src/main/**/*.js"],
    languageOptions: {
      sourceType: "commonjs",
      globals: {
        process: "readonly",
        console: "readonly",
        Buffer: "readonly",
        setTimeout: "readonly",
        clearTimeout: "readonly",
        __dirname: "readonly",
        TextDecoder: "readonly",
        TextEncoder: "readonly",
      },
    },
    rules: {
      "@typescript-eslint/no-require-imports": "off",
      "no-restricted-syntax": ["error", ...BANNED_SYNTAX],
    },
  },
);

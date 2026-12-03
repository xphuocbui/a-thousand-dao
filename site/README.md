# Cultivation World Compendium (`site/`)

Static web compendium, interactive world map, Đạo Đồ tree explorer, and build planner for *A Thousand Dao*.

## Local Preview

Run the local development server from the repository root:

```bash
python -I tools/site/serve.py --open
```

> **Note:** Opening `site/index.html` directly via `file://` will break `fight_core.wasm` (and other module/fetch requests) due to browser `file://` origin restrictions. Always use `tools/site/serve.py` for local previews.

## Rebuilding & Verifying after Game Data Edits

After editing game design data, rebuild the site bundles and run the full verification suite:

```bash
python -I tools/site/build_site.py
python -I tools/site/verify_site.py
```

## Rebuilding WebAssembly (`fight_core.wasm`)

Only needed if `native/fight_core/src/` changes:

```bash
python -I native/fight_core/wasm/build_wasm.py && node native/fight_core/wasm/verify_wasm.cjs
```

Requires the Emscripten SDK installed at `%LOCALAPPDATA%\emsdk`.

## Deploying to Cloudflare Pages (Recommended)

Recommended for private repositories and zero Git LFS bandwidth usage:

1. **First-time setup:**
   ```bash
   npx wrangler login
   npx wrangler pages project create a-thousand-dao
   ```
   *(Configure any custom domain in the Cloudflare Dashboard under Workers & Pages → `a-thousand-dao` → Custom domains.)*

2. **Build & deploy:**
   ```bash
   python -I tools/site/build_site.py --dist dist --web-optimize
   npx wrangler pages deploy dist --project-name=a-thousand-dao --branch=main
   ```

## GitHub Pages Alternative

Automated deployment is also configured in `.github/workflows/site-pages.yml`. Note that GitHub Pages requires a public repository (or GitHub Pro for private repos) and counts media downloads against Git LFS bandwidth.

## Managing the Deployed Site (Cloudflare Pages)

### Custom Domain vs. Free Subdomain
- **Free subdomain**: `https://<project-name>.pages.dev` (e.g., `https://a-thousand-dao.pages.dev`) is free forever with automatic HTTPS.
- **Custom domain (optional)**: Register via Cloudflare Registrar or another registrar (~$10–12/yr), then connect it under **Workers & Pages → `<project>` → Custom domains**.

### Making the Site Private (Tester Email Allowlist)
Use **Cloudflare Zero Trust Access** (free up to 50 users):
1. Go to **Workers & Pages → `<project>` → Settings → General → Access Policy → Enable Access Policy → Manage policies**.
2. In **Zero Trust → Access → Applications → Configure**, verify **both** domains are listed under **Application domain**:
   - `a-thousand-dao.pages.dev` (production)
   - `*.a-thousand-dao.pages.dev` (previews)
3. Under **Policies → Add policy**: set Action to **Allow**, **Include → Emails** (add your email and tester emails), set **Session duration** (e.g., `7 days` or `1 month`), and **Save**.

### Turning the Site Off / Pausing
- **Complete takedown**: Go to **Workers & Pages → `<project>` → Settings → Delete project**, or run:
  ```bash
  npx wrangler pages project delete a-thousand-dao
  ```
- **Temporary maintenance / pause**: Deploy a small folder containing a placeholder `index.html`, then redeploy `dist/` when ready to resume.

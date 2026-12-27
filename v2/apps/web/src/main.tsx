import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "./theme/rosewood.css";
import { App } from "./App.js";
import { preloadCoreUiAssets } from "./ui/components/asset_preloader.js";
import { loadPortraitManifest } from "./ui/windows/character/portrait_resolver.js";

const rootEl = document.getElementById("root");
if (rootEl === null) {
  throw new Error("Missing #root mount element");
}

createRoot(rootEl).render(
  <StrictMode>
    <App />
  </StrictMode>,
);

void preloadCoreUiAssets();
void loadPortraitManifest();

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "./theme/rosewood.css";
import { App } from "./App.js";

const rootEl = document.getElementById("root");
if (rootEl === null) {
  throw new Error("Missing #root mount element");
}

createRoot(rootEl).render(
  <StrictMode>
    <App />
  </StrictMode>,
);

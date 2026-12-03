/**
 * Cultivation World Compendium — Runtime Site Configuration.
 *
 * In repository mode (`buildMode: "repo"`), media paths resolve directly to
 * the repository's `assets/` directory:
 *   - from `site/index.html`            -> `../assets/<rel>`
 *   - from `site/<section>/index.html`  -> `../../assets/<rel>`
 *
 * A distribution build (`--dist`) swaps this file so media resolves to
 * `./media` and `../media` with `buildMode: "dist"`.
 */
window.SITE_CONFIG = {
  mediaBaseFromRoot: "../assets",
  mediaBaseFromPage: "../../assets",
  buildMode: "repo"
};

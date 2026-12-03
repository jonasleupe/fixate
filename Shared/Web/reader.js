/*
 * Glue between the native reader (WKWebView) and the Fixate core.
 * Native → page: FixateReader.update / highlight / setSeek.
 * Page → native: messageHandlers.fixate {type: "ready" | "seek"}.
 */
(function () {
  "use strict";
  const post = (msg) => {
    try { window.webkit.messageHandlers.fixate.postMessage(msg); } catch (_) {}
  };
  const root = () => document.querySelector("main");

  function applySettings(s) {
    if (!s) return;
    if (s.theme) document.documentElement.setAttribute("data-theme", s.theme);
    if (typeof s.enabled === "boolean") Fixate.setEnabled(document.documentElement, s.enabled);
    if (typeof s.ratio === "number" && Math.abs(s.ratio - Fixate.ratio) > 0.001) Fixate.setRatio(root(), s.ratio);
    if (typeof s.fontSize === "number") document.body.style.fontSize = s.fontSize + "px";
  }

  window.FixateReader = {
    update: applySettings,
    highlight(i) { Fixate.highlight(root(), i, true); },
    setSeek(on) { document.documentElement.classList.toggle("fx-seek", !!on); },
  };

  document.addEventListener("click", (e) => {
    if (!document.documentElement.classList.contains("fx-seek")) return;
    const w = e.target.closest && e.target.closest("fx-w");
    if (!w) return;
    e.preventDefault();
    e.stopPropagation();
    post({ type: "seek", index: Number(w.getAttribute("data-i")) });
  }, true);

  function start() {
    const s = window.__FIXATE__ || {};
    applySettings({ theme: s.theme, enabled: s.enabled, fontSize: s.fontSize });
    Fixate.apply(root(), { ratio: typeof s.ratio === "number" ? s.ratio : 0.5, sync: true });
    post({ type: "ready", blocks: Fixate.speechBlocks(root()) });
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();

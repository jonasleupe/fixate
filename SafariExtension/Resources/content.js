/*
 * Fixate for Safari: bionic emphasis in place on the live page, or a
 * full-screen reader overlay with read-aloud. Controlled from popup.js.
 */
(() => {
  "use strict";
  if (window.top !== window || window.__fixateContent) return;
  window.__fixateContent = true;

  const api = typeof browser !== "undefined" ? browser : chrome;
  const settings = { ratio: 0.5, fontSize: 24, theme: "auto", bionic: true, autoApply: false };
  let inPlace = false;
  let observer = null;
  let reader = null;

  // ---------- settings ----------

  async function loadSettings() {
    try {
      const stored = await api.storage.local.get(["fontSize", "theme", "bionic", "autoApply"]);
      for (const k of Object.keys(settings)) if (stored[k] !== undefined) settings[k] = stored[k];
    } catch (_) {}
  }

  api.storage.onChanged.addListener((changes) => {
    const ratioBefore = settings.ratio;
    for (const [k, v] of Object.entries(changes)) if (k in settings) settings[k] = v.newValue;
    if (settings.ratio !== ratioBefore) {
      if (inPlace) Fixate.setRatio(document.body, settings.ratio);
      if (reader) Fixate.setRatio(reader.main, settings.ratio);
    }
    if (reader) reader.applyLook();
    if ("autoApply" in changes && settings.autoApply && !inPlace) enableInPlace();
  });

  // ---------- in place ----------

  function enableInPlace() {
    if (inPlace) return;
    inPlace = true;
    Fixate.apply(document.body, { ratio: settings.ratio }).then(observe);
  }

  function disableInPlace() {
    inPlace = false;
    if (observer) observer.disconnect();
    observer = null;
    Fixate.remove(document.body);
  }

  // Infinite scroll and client-rendered pages add text later.
  function observe() {
    if (!inPlace || observer) return;
    let pending = new Set();
    let timer = null;
    observer = new MutationObserver((records) => {
      for (const r of records) {
        for (const n of r.addedNodes) {
          const el = n.nodeType === 1 ? n : n.parentElement;
          if (!el || el.closest("fx-w") || el.closest("#fixate-reader-host")) continue;
          pending.add(el);
        }
      }
      if (pending.size && !timer) {
        timer = setTimeout(() => {
          const batch = pending;
          pending = new Set();
          timer = null;
          observer.disconnect();
          for (const el of batch) if (el.isConnected) Fixate.apply(el, { ratio: settings.ratio, sync: true });
          observer.observe(document.body, { childList: true, subtree: true });
        }, 300);
      }
    });
    observer.observe(document.body, { childList: true, subtree: true });
  }

  // ---------- reader overlay ----------

  async function readerCSS() {
    let css = "";
    try { css = await (await fetch(api.runtime.getURL("reader.css"))).text(); } catch (_) {}
    // reader.css targets a whole document; re-scope it to the shadow root.
    return css
      .replace(/:root\[([^\]]+)\]/g, ":host([$1])")
      .replace(/:root/g, ":host")
      .replace(/(^|\n)html\s*\{/g, "$1.fx-html {")
      .replace(/(^|\n)body\s*\{/g, "$1.fx-body {");
  }

  const OVERLAY_CSS = `
    :host { all: initial; position: fixed; inset: 0; z-index: 2147483647; display: block; }
    .fx-html { position: absolute; inset: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; overscroll-behavior: contain; }
    .fx-bar {
      position: absolute; left: 50%; bottom: calc(16px + env(safe-area-inset-bottom));
      transform: translateX(-50%); display: flex; gap: 4px; align-items: center;
      padding: 6px; border-radius: 999px;
      background: color-mix(in srgb, var(--bg) 72%, transparent);
      -webkit-backdrop-filter: blur(20px) saturate(1.6); backdrop-filter: blur(20px) saturate(1.6);
      box-shadow: 0 6px 24px rgba(0,0,0,.18), inset 0 0 0 0.5px var(--rule);
      font: 600 15px "Fixate Inter", -apple-system, system-ui, sans-serif; color: var(--text);
    }
    .fx-bar button {
      all: unset; cursor: pointer; min-width: 44px; height: 44px; padding: 0 12px; border-radius: 999px;
      display: inline-flex; align-items: center; justify-content: center; gap: 6px; color: var(--text);
      -webkit-tap-highlight-color: transparent;
    }
    .fx-bar button:active { background: var(--quote); }
    .fx-bar svg { width: 20px; height: 20px; fill: currentColor; }
    .fx-hint { font-weight: 400; font-size: 13px; color: var(--muted); padding: 0 6px; display: none; }
    :host(.fx-reading) .fx-hint { display: inline; }
    .fx-loading { padding: 40vh 24px; text-align: center; color: var(--muted); font: 16px -apple-system, sans-serif; }
  `;

  const ICONS = {
    close: '<svg viewBox="0 0 24 24"><path d="M6.4 5 12 10.6 17.6 5 19 6.4 13.4 12 19 17.6 17.6 19 12 13.4 6.4 19 5 17.6 10.6 12 5 6.4z"/></svg>',
    play: '<svg viewBox="0 0 24 24"><path d="M7 4.5v15l13-7.5z"/></svg>',
    pause: '<svg viewBox="0 0 24 24"><path d="M6 4h4.5v16H6zM13.5 4H18v16h-4.5z"/></svg>',
    stop: '<svg viewBox="0 0 24 24"><path d="M6 6h12v12H6z"/></svg>',
  };

  function ensureInter() {
    if (document.getElementById("fixate-inter-face")) return;
    const st = document.createElement("style");
    st.id = "fixate-inter-face";
    st.textContent = `@font-face{font-family:"Fixate Inter";src:url("${api.runtime.getURL("Inter.ttf")}") format("truetype");font-weight:100 900;font-style:normal;font-display:swap}`;
    (document.head || document.documentElement).appendChild(st);
  }

  async function openReader() {
    if (reader) return;
    ensureInter();
    const host = document.createElement("div");
    host.id = "fixate-reader-host";
    host.setAttribute("data-fixate-skip", "");
    const shadow = host.attachShadow({ mode: "open" });
    shadow.innerHTML = `<style>${OVERLAY_CSS}</style><div class="fx-html"><div class="fx-body"><div class="fx-loading">Preparing reader…</div></div></div>`;
    document.documentElement.appendChild(host);
    const prevOverflow = document.documentElement.style.overflow;
    document.documentElement.style.overflow = "hidden";

    const css = await readerCSS();
    const style = document.createElement("style");
    style.textContent = css;
    shadow.prepend(style);

    let article = null;
    try {
      const clone = document.cloneNode(true);
      // Don't let our own (or in-place) markup leak into the article.
      clone.querySelectorAll("#fixate-reader-host").forEach((n) => n.remove());
      article = new Readability(clone, { charThreshold: 250 }).parse();
    } catch (_) {}

    const body = shadow.querySelector(".fx-body");
    if (!article || !article.content) {
      body.innerHTML = `<div class="fx-loading">No readable article found on this page.</div>`;
    } else {
      const esc = (s) => String(s || "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
      const minutes = Math.max(1, Math.round((article.length || 0) / 5 / 230));
      const site = article.siteName || location.hostname.replace(/^www\./, "");
      body.innerHTML = `<main>
        <header class="fx-header">
          <div class="fx-site" data-fixate-skip>Source: ${esc(site)}</div>
          ${article.title ? `<h1 class="fx-title">${esc(article.title)}</h1>` : ""}
          <div class="fx-meta" data-fixate-skip>${article.byline ? `<span>${esc(article.byline)}</span>` : ""}<span>${minutes} min read</span></div>
        </header>
        <article id="content">${article.content}</article>
      </main>`;
    }

    const bar = document.createElement("div");
    bar.className = "fx-bar";
    bar.innerHTML = `
      <button data-a="close" aria-label="Close reader">${ICONS.close}</button>
      <button data-a="bionic" aria-label="Toggle bionic reading">Bi</button>
      <button data-a="play" aria-label="Read aloud">${ICONS.play}</button>
      <span class="fx-hint">Tap a word to jump</span>
      <button data-a="stop" aria-label="Stop reading" hidden>${ICONS.stop}</button>`;
    shadow.appendChild(bar);

    const main = shadow.querySelector("main");
    const speech = main ? createSpeech(main, host, bar) : null;

    reader = {
      host,
      main: main || body,
      applyLook() {
        host.setAttribute("data-theme", settings.theme);
        body.style.fontSize = settings.fontSize + "px";
        Fixate.setEnabled(body, settings.bionic);
        bar.querySelector('[data-a="bionic"]').style.opacity = settings.bionic ? "1" : "0.45";
      },
      close() {
        if (speech) speech.stop();
        host.remove();
        document.documentElement.style.overflow = prevOverflow;
        reader = null;
      },
    };
    reader.applyLook();
    if (main) Fixate.apply(main, { ratio: settings.ratio, styleTarget: shadow, sync: true });

    bar.addEventListener("click", (e) => {
      const b = e.target.closest("button");
      if (!b) return;
      const a = b.getAttribute("data-a");
      if (a === "close") reader.close();
      if (a === "bionic") api.storage.local.set({ bionic: !settings.bionic });
      if (a === "play" && speech) speech.toggle();
      if (a === "stop" && speech) speech.stop();
    });
  }

  /** Web Speech read-aloud with per-word highlighting via boundary events. */
  function createSpeech(main, host, bar) {
    const synth = window.speechSynthesis;
    let blocks = null;
    let block = 0;
    let token = 0;
    let playing = false;
    let active = false;
    const playBtn = bar.querySelector('[data-a="play"]');
    const stopBtn = bar.querySelector('[data-a="stop"]');
    const lang = document.documentElement.lang || navigator.language;

    function render() {
      playBtn.innerHTML = playing ? ICONS.pause : ICONS.play;
      stopBtn.hidden = !active;
      host.classList.toggle("fx-reading", active);
      main.classList.toggle("fx-seek", active);
    }

    function speakFrom(b, k) {
      const my = ++token;
      synth.cancel();
      if (b >= blocks.length) return stop();
      block = b;
      const blk = blocks[b];
      const base = blk.starts[k] || 0;
      const u = new SpeechSynthesisUtterance(blk.text.slice(base));
      u.lang = lang;
      u.rate = 1;
      u.onboundary = (e) => {
        if (my !== token || e.name === "sentence") return;
        const off = e.charIndex + base;
        let i = 0;
        while (i + 1 < blk.starts.length && blk.starts[i + 1] <= off) i++;
        Fixate.highlight(main, blk.first + i, true);
      };
      u.onend = () => { if (my === token && playing) speakFrom(b + 1, 0); };
      Fixate.highlight(main, blk.first + k, true);
      synth.speak(u);
      playing = true;
      active = true;
      render();
    }

    function playFromWord(index) {
      blocks = blocks || Fixate.speechBlocks(main);
      if (!blocks.length) return;
      let b = blocks.findIndex((x) => index >= x.first && index < x.first + x.starts.length);
      if (b < 0) b = 0;
      speakFrom(b, Math.max(0, index - blocks[b].first));
    }

    function toggle() {
      if (playing) { synth.pause(); playing = false; render(); return; }
      if (active && synth.paused) { synth.resume(); playing = true; render(); return; }
      blocks = blocks || Fixate.speechBlocks(main);
      if (blocks.length) speakFrom(active ? block : 0, 0);
    }

    function stop() {
      token++;
      synth.cancel();
      playing = false;
      active = false;
      Fixate.highlight(main, -1);
      render();
    }

    main.addEventListener("click", (e) => {
      if (!active) return;
      const w = e.target.closest && e.target.closest("fx-w");
      if (!w) return;
      e.preventDefault();
      e.stopPropagation();
      playFromWord(Number(w.getAttribute("data-i")));
    }, true);

    return { toggle, stop };
  }

  // ---------- messaging ----------

  api.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
    switch (msg && msg.cmd) {
      case "status": break;
      case "enableInPlace": enableInPlace(); break;
      case "disableInPlace": disableInPlace(); break;
      case "openReader": openReader(); break;
      case "closeReader": if (reader) reader.close(); break;
    }
    sendResponse({ inPlace, reader: !!reader });
    return false;
  });

  loadSettings().then(() => { if (settings.autoApply) enableInPlace(); });
})();

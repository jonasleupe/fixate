(async () => {
  "use strict";
  const api = typeof browser !== "undefined" ? browser : chrome;
  const $ = (id) => document.getElementById(id);
  const SAMPLE = "Your eyes jump between fixation points; your brain fills in the rest.";

  // The app's settings (App Group) are the source of truth; mirror them into
  // extension storage so content scripts can read them.
  let s = { fontSize: 24, theme: "auto", bionic: true, autoApply: false };
  try {
    Object.assign(s, await api.storage.local.get(["fontSize", "theme", "bionic", "autoApply"]));
  } catch (_) {}
  try {
    const native = await api.runtime.sendNativeMessage("application.id", { type: "get" });
    if (native && typeof native.fontSize === "number") {
      s = { ...s, fontSize: native.fontSize, theme: native.theme || s.theme, bionic: native.bionic !== false };
      await api.storage.local.set({ fontSize: s.fontSize, theme: s.theme, bionic: s.bionic });
    }
  } catch (_) {}

  async function save(patch) {
    Object.assign(s, patch);
    await api.storage.local.set(patch);
    const { autoApply, ...shared } = patch;
    if (Object.keys(shared).length) {
      try { await api.runtime.sendNativeMessage("application.id", { type: "set", ...shared }); } catch (_) {}
    }
  }

  async function tab() {
    const [t] = await api.tabs.query({ active: true, currentWindow: true });
    return t;
  }

  async function send(cmd) {
    const t = await tab();
    if (!t) return null;
    try { return await api.tabs.sendMessage(t.id, { cmd }); } catch (_) { return null; }
  }

  function renderPreview() {
    const p = $("preview");
    p.textContent = SAMPLE;
    Fixate.apply(p, { ratio: 0.5, sync: true });
  }

  function renderThemes() {
    document.querySelectorAll("#themes button").forEach((b) => b.classList.toggle("on", b.dataset.theme === s.theme));
  }

  const showSize = () => { $("fontSize").value = s.fontSize; $("sizeValue").textContent = s.fontSize + " pt"; };
  showSize();
  $("auto").checked = !!s.autoApply;
  renderPreview();
  renderThemes();

  const status = await send("status");
  $("inplace").checked = !!(status && status.inPlace);
  if (!status) {
    $("inplace").disabled = true;
    $("reader").disabled = true;
    $("reader").textContent = "Not available on this page";
  }

  $("reader").addEventListener("click", async () => {
    await send("openReader");
    window.close();
  });
  $("inplace").addEventListener("change", (e) => send(e.target.checked ? "enableInPlace" : "disableInPlace"));
  $("auto").addEventListener("change", (e) => {
    save({ autoApply: e.target.checked });
    if (e.target.checked) { $("inplace").checked = true; send("enableInPlace"); }
  });
  const setSize = (n) => {
    const size = Math.min(34, Math.max(16, Math.round(n)));
    s.fontSize = size;
    showSize();
    save({ fontSize: size });
  };
  $("fontSize").addEventListener("input", (e) => { s.fontSize = Number(e.target.value); showSize(); });
  $("fontSize").addEventListener("change", (e) => setSize(Number(e.target.value)));
  $("smaller").addEventListener("click", () => setSize(s.fontSize - 1));
  $("larger").addEventListener("click", () => setSize(s.fontSize + 1));
  $("themes").addEventListener("click", (e) => {
    const b = e.target.closest("button");
    if (!b) return;
    save({ theme: b.dataset.theme });
    renderThemes();
  });
})();

/*
 * Fixate core — bionic-style fixation points for any DOM.
 *
 * Shared by the in-app reader, the share extension and the Safari web
 * extension. Words are wrapped in <fx-w> with the leading part in <fx-b>.
 * Custom tag names keep page CSS (which often targets b/span) from
 * interfering when we transform a live page in place.
 */
(function (global) {
  "use strict";
  if (global.Fixate) return;

  const SKIP = new Set([
    "SCRIPT", "STYLE", "NOSCRIPT", "CODE", "PRE", "KBD", "SAMP", "VAR",
    "TEXTAREA", "INPUT", "SELECT", "OPTION", "BUTTON", "SVG", "MATH",
    "IFRAME", "CANVAS", "TEMPLATE", "FX-W", "FX-T", "HEAD", "TITLE",
  ]);
  const BLOCK_SELECTOR =
    "p,li,h1,h2,h3,h4,h5,h6,blockquote,figcaption,dd,dt,td,th,caption,summary,div,section,article,header,footer,aside,main";
  // A word starts with a letter or digit and may continue with letters,
  // combining marks, digits, apostrophes and inner hyphens.
  const WORD = /[\p{L}\p{N}][\p{L}\p{M}\p{N}'’\-]*/gu;
  const STYLE_ID = "fixate-core-style";
  // Each word fades from bold to regular: the fixation part is split into
  // up to three steps (700 → 600 → 500), the rest stays regular.
  const CSS =
    "fx-w{display:inline}" +
    "fx-b.w1{font-weight:700}fx-b.w2{font-weight:600}fx-b.w3{font-weight:500}" +
    ":is(h1,h2,h3,h4,h5,h6,strong,b,th) fx-b:is(.w2,.w3){font-weight:inherit}" +
    ".fx-off fx-b.w1,.fx-off fx-b.w2,.fx-off fx-b.w3{font-weight:inherit}" +
    "fx-w.fx-speaking{background:var(--fx-highlight,rgba(255,204,0,.45));border-radius:3px;box-shadow:0 0 0 2px var(--fx-highlight,rgba(255,204,0,.45))}" +
    ".fx-seek fx-w{cursor:pointer}";
  const STEPS = 3;
  const XHTML = "http://www.w3.org/1999/xhtml";
  // Icon fonts draw a glyph from a ligature word ("menu", "search"); splitting
  // the word breaks the ligature and shows the raw text instead.
  const ICON_CLASS = /(^|[\s_-])(icons?|material-icons\S*|material-symbols\S*|glyphicons?|fa[srlbdk]?|bi|codicon|octicon)($|[\s_-])/i;
  // In-place on a live page (`preserve`): wrap each transformed text run in
  // <fx-t> so flex and grid parents still see one item, not one per word.
  // Text the page already sets semi-bold keeps its weight; only the first
  // step goes bolder, so the fade never makes text lighter than the page.
  const PRESERVE_CSS =
    "fx-t{display:inline}" +
    "fx-t.fx-heavy fx-b{font-weight:inherit}fx-t.fx-heavy fx-b.w1{font-weight:bolder}";

  let ratio = 0.5;
  let nextIndex = 0;
  let speakingEl = null;

  function boldLength(chars, r) {
    const n = chars.length;
    if (n <= 1) return n;
    if (n <= 3) return Math.max(1, Math.floor(n * r + 0.25));
    return Math.min(n, Math.ceil(n * r));
  }

  /** Weight step (1–3) for each of the first `k` characters. */
  function steps(k) {
    const out = [];
    for (let i = 0; i < k; i++) out.push(1 + Math.floor((i * STEPS) / k));
    return out;
  }

  function fillWord(el, word) {
    const chars = Array.from(word);
    const k = boldLength(chars, ratio);
    const levels = steps(k);
    el.textContent = "";
    // Group consecutive characters that share a weight into one element.
    let i = 0;
    while (i < k) {
      let j = i;
      while (j < k && levels[j] === levels[i]) j++;
      const b = document.createElement("fx-b");
      b.className = "w" + levels[i];
      b.textContent = chars.slice(i, j).join("");
      el.appendChild(b);
      i = j;
    }
    if (k < chars.length) el.appendChild(document.createTextNode(chars.slice(k).join("")));
  }

  function acceptable(node) {
    let el = node.parentElement;
    while (el) {
      // SVG/MathML text can't hold HTML elements (and tagName is lowercase there).
      if (el.namespaceURI !== XHTML) return false;
      if (SKIP.has(el.tagName)) return false;
      if (typeof el.className === "string" && el.className && ICON_CLASS.test(el.className)) return false;
      if (el.isContentEditable) return false;
      if (el.hasAttribute && el.hasAttribute("data-fixate-skip")) return false;
      el = el.parentElement;
    }
    return /[\p{L}\p{N}]/u.test(node.data);
  }

  function transformTextNode(node, preserve, heavy) {
    const text = node.data;
    WORD.lastIndex = 0;
    let match;
    let last = 0;
    const frag = document.createDocumentFragment();
    while ((match = WORD.exec(text))) {
      if (match.index > last) frag.appendChild(document.createTextNode(text.slice(last, match.index)));
      const w = document.createElement("fx-w");
      w.setAttribute("data-i", String(nextIndex++));
      fillWord(w, match[0]);
      frag.appendChild(w);
      last = match.index + match[0].length;
    }
    if (last === 0) return;
    if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
    if (preserve) {
      const t = document.createElement("fx-t");
      if (heavy) t.className = "fx-heavy";
      t.appendChild(frag);
      node.parentNode.replaceChild(t, node);
      return;
    }
    node.parentNode.replaceChild(frag, node);
  }

  function collectTextNodes(root) {
    const out = [];
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
      acceptNode: (n) => (acceptable(n) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT),
    });
    let n;
    while ((n = walker.nextNode())) out.push(n);
    return out;
  }

  function ensureStyle(target, preserve) {
    const host = target && target.nodeType === 11 ? target : document.head || document.documentElement;
    let style = host.querySelector && host.querySelector("#" + STYLE_ID);
    if (!style) {
      style = document.createElement("style");
      style.id = STYLE_ID;
      style.textContent = CSS;
      host.appendChild(style);
    }
    if (preserve && !style.textContent.includes(PRESERVE_CSS)) style.textContent += PRESERVE_CSS;
  }

  /** Whether each node's parent is already semi-bold (read before any DOM change: one style pass). */
  function heavyFlags(nodes) {
    const cache = new Map();
    return nodes.map((n) => {
      const p = n.parentElement;
      if (!p) return false;
      if (!cache.has(p)) cache.set(p, (parseInt(getComputedStyle(p).fontWeight, 10) || 400) >= 600);
      return cache.get(p);
    });
  }

  /**
   * Wrap every word under `root`. Large pages are processed in slices so the
   * page stays responsive. Resolves when done.
   */
  function apply(root, options) {
    options = options || {};
    if (typeof options.ratio === "number") ratio = options.ratio;
    const preserve = !!options.preserve;
    ensureStyle(options.styleTarget || (root.getRootNode && root.getRootNode()), preserve);
    const nodes = collectTextNodes(root);
    const heavy = preserve ? heavyFlags(nodes) : [];
    const run = (i) => nodes[i].parentNode && transformTextNode(nodes[i], preserve, heavy[i]);
    const sync = options.sync || nodes.length < 600;
    if (sync) {
      for (let i = 0; i < nodes.length; i++) run(i);
      return Promise.resolve(nodes.length);
    }
    return new Promise((resolve) => {
      let i = 0;
      function step() {
        const end = Math.min(nodes.length, i + 300);
        for (; i < end; i++) run(i);
        if (i < nodes.length) setTimeout(step, 0);
        else resolve(nodes.length);
      }
      step();
    });
  }

  /** Re-render existing words with a new bold ratio. */
  function setRatio(root, r) {
    ratio = r;
    (root || document).querySelectorAll("fx-w").forEach((el) => fillWord(el, el.textContent));
  }

  /** Undo `apply`, restoring plain text nodes. */
  function remove(root) {
    root = root || document.body;
    root.querySelectorAll("fx-w").forEach((el) => {
      el.replaceWith(document.createTextNode(el.textContent));
    });
    root.querySelectorAll("fx-t").forEach((el) => el.replaceWith(...el.childNodes));
    root.normalize();
    speakingEl = null;
  }

  function setEnabled(root, enabled) {
    const el = root && root.host ? root.host : root && root.nodeType === 1 ? root : document.documentElement;
    el.classList.toggle("fx-off", !enabled);
  }

  /**
   * Text segments for speech. Each block is the readable text of one block
   * element plus the character offset where each word starts, so native or
   * Web Speech boundary callbacks can be mapped back to a word index.
   */
  function speechBlocks(root) {
    const blocks = [];
    let current = null;
    let currentBlockEl = null;
    let lastWord = null;
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    let n;
    while ((n = walker.nextNode())) {
      const parent = n.parentElement;
      if (!parent) continue;
      if (parent.closest("script,style,noscript,[data-fixate-skip],figure img")) continue;
      const blockEl = parent.closest(BLOCK_SELECTOR) || root;
      if (blockEl !== currentBlockEl) {
        if (current && current.starts.length) blocks.push(current);
        current = { text: "", starts: [], first: -1 };
        currentBlockEl = blockEl;
      }
      const w = parent.closest("fx-w");
      if (w && w !== lastWord) {
        current.starts.push(current.text.length);
        if (current.first < 0) current.first = Number(w.getAttribute("data-i"));
        lastWord = w;
      }
      current.text += n.data;
    }
    if (current && current.starts.length) blocks.push(current);
    // Word indices inside a block are consecutive, so `first + k` addresses word k.
    return blocks;
  }

  function wordAt(root, index) {
    return (root || document).querySelector('fx-w[data-i="' + index + '"]');
  }

  function highlight(root, index, scroll) {
    if (speakingEl) speakingEl.classList.remove("fx-speaking");
    speakingEl = index == null || index < 0 ? null : wordAt(root, index);
    if (!speakingEl) return;
    speakingEl.classList.add("fx-speaking");
    if (scroll === false) return;
    const rect = speakingEl.getBoundingClientRect();
    const vh = window.innerHeight || document.documentElement.clientHeight;
    if (rect.top < vh * 0.15 || rect.bottom > vh * 0.75) {
      speakingEl.scrollIntoView({ block: "center", behavior: "smooth" });
    }
  }

  global.Fixate = {
    apply,
    remove,
    setRatio,
    setEnabled,
    speechBlocks,
    highlight,
    wordAt,
    get ratio() { return ratio; },
  };
})(typeof window !== "undefined" ? window : this);

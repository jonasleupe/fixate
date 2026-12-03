/*
 * Runs inside a blank, offscreen WKWebView. Parses raw page HTML with
 * DOMParser (page scripts never execute) and hands it to Mozilla Readability.
 * Social posts (X/Twitter) aren't articles, so they get their own path.
 */
(function () {
  "use strict";

  const esc = (s) => String(s || "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const meta = (doc, ...names) => {
    for (const n of names) {
      const el = doc.querySelector(`meta[property="${n}"], meta[name="${n}"]`);
      const v = el && el.getAttribute("content");
      if (v && v.trim()) return v.trim();
    }
    return "";
  };
  const paragraphs = (text) =>
    String(text)
      .split(/\n{1,}/)
      .map((l) => l.trim())
      .filter(Boolean)
      .map((l) => `<p>${esc(l)}</p>`)
      .join("\n");

  function isPostURL(url) {
    try {
      const u = new URL(url);
      return /(^|\.)(x|twitter)\.com$/i.test(u.hostname) && /\/status(es)?\/\d+/.test(u.pathname);
    } catch (_) {
      return false;
    }
  }

  /** A post from X: live DOM text when Safari shared it, otherwise the server-rendered meta tags. */
  function parsePost(doc) {
    let content = "";
    const live = doc.querySelector('article [data-testid="tweetText"], [data-testid="tweetText"]');
    if (live) {
      // Keep links and line breaks from the real post.
      live.querySelectorAll("img[alt]").forEach((img) => img.replaceWith(doc.createTextNode(img.getAttribute("alt"))));
      content = paragraphs(live.textContent);
    }
    let text = meta(doc, "og:description", "twitter:description", "description");
    if (!text) {
      const m = (doc.title || "").match(/on X: "([\s\S]*)" \/ X$/);
      if (m) text = m[1];
    }
    if (!content && text) content = paragraphs(text);
    if (!content) return null;

    const author = meta(doc, "og:title", "twitter:title").replace(/\s+on (X|Twitter)$/i, "");
    const when = meta(doc, "article:published_time");
    let date = "";
    if (when) {
      const d = new Date(when);
      if (!isNaN(d)) date = d.toLocaleDateString(undefined, { day: "numeric", month: "short", year: "numeric" });
    }
    const plain = content.replace(/<[^>]+>/g, "");
    return {
      title: "",
      byline: [author, date].filter(Boolean).join(" · "),
      siteName: "X",
      excerpt: "",
      content,
      length: plain.length,
      lang: (doc.documentElement.getAttribute("lang") || "").trim(),
      publishedTime: when,
      isPost: true,
    };
  }

  window.FixateExtract = {
    parse(html, url) {
      const doc = new DOMParser().parseFromString(html, "text/html");
      if (url) {
        let base = doc.querySelector("base[href]");
        if (!base) {
          base = doc.createElement("base");
          base.setAttribute("href", url);
          (doc.head || doc.documentElement).prepend(base);
        }
      }
      if (isPostURL(url)) {
        const post = parsePost(doc);
        if (post) return post;
      }
      const lang = (doc.documentElement.getAttribute("lang") || "").trim();
      const article = new Readability(doc, { charThreshold: 250, keepClasses: false }).parse();
      if (!article || !article.content) return null;
      return {
        title: article.title || "",
        byline: article.byline || "",
        siteName: article.siteName || "",
        excerpt: article.excerpt || "",
        content: article.content,
        length: article.length || 0,
        lang: article.lang || lang,
        publishedTime: article.publishedTime || "",
        isPost: false,
      };
    },
  };
})();

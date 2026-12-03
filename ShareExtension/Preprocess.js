// Safari runs this in the shared page before the extension opens, so the
// extension sees the page exactly as the user does (including content behind
// a login or rendered by JavaScript).
var FixatePreprocessor = function () {};

FixatePreprocessor.prototype = {
  run: function (args) {
    var html = "";
    try { html = document.documentElement.outerHTML; } catch (e) {}
    args.completionFunction({
      url: document.URL,
      title: document.title,
      html: html,
    });
  },
  finalize: function (args) {},
};

var ExtensionPreprocessingJS = new FixatePreprocessor();

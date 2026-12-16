// Loaded in app.html's head, after the theme stylesheets and before the first paint. A file of its own (not inline):
// the page's content policy only runs scripts from here.
//
// The theme and the mode, as the old app keeps them in this browser (its ui/Theme.kt), so a choice made in one app
// holds in the other: `ap-theme` = `<theme>:<mode>` (the theme by its code, e.g. `xbox-series`; the mode `light`,
// `dark` or `auto`; an older bare `light` or `dark` is the default theme in that mode), and `ap-font` =
// `<choice>:<scope>` (the choice empty for the theme's own font). Sets `<html data-theme data-mode>` (themes.css'
// selectors: the theme's code, the mode light or dark, automatic resolved by the device's setting and following it),
// `data-font` and `data-font-scope`, the browser's `color-scheme` and its bar colour. The app reads and changes it all
// through `window.randogeddonTheme`.
(function (window) {
  'use strict';
  var THEME_KEY = 'ap-theme';
  var FONT_KEY = 'ap-font';
  var DEFAULT_THEME = 'randogeddon';
  var MODES = ['light', 'dark', 'auto'];
  var SCOPES = ['auto', 'all', 'headings'];
  // A theme's code as Theme.kt stores it: at most 16 characters
  var CODE = /^[a-z0-9-]{1,16}$/;

  /** `{ theme, mode }` of a stored `ap-theme` (`null` or anything unreadable: the default theme, automatic). */
  function parseTheme(stored) {
    if (stored === 'light' || stored === 'dark') return { theme: DEFAULT_THEME, mode: stored };
    var parts = typeof stored === 'string' ? stored.split(':') : [];
    return {
      theme: parts[0] && CODE.test(parts[0]) ? parts[0] : DEFAULT_THEME,
      mode: MODES.indexOf(parts[1]) >= 0 ? parts[1] : 'auto',
    };
  }

  /** `{ choice, scope }` of a stored `ap-font`: the choice `null` for the theme's own, the scope `auto` if unknown. */
  function parseFont(stored) {
    var parts = typeof stored === 'string' ? stored.split(':') : [];
    return {
      choice: parts[0] && CODE.test(parts[0]) ? parts[0] : null,
      scope: SCOPES.indexOf(parts[1]) >= 0 ? parts[1] : 'auto',
    };
  }

  /** `light` or `dark`: [mode] itself, or for `auto` the device's setting. */
  function resolveMode(mode, systemDark) {
    if (mode === 'light' || mode === 'dark') return mode;
    return systemDark ? 'dark' : 'light';
  }

  function load(key) {
    try {
      return window.localStorage.getItem(key);
    } catch (e) {
      return null;
    }
  }

  function save(key, value) {
    try {
      window.localStorage.setItem(key, value);
    } catch (e) {
      // Storage refused (a private window's limits): the choice holds until the page is left
    }
  }

  var media = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;
  var still = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
  var changing = 0;
  var waiting = false;
  var state = parseTheme(load(THEME_KEY));
  var font = parseFont(load(FONT_KEY));
  var listeners = [];

  function current() {
    return {
      theme: state.theme,
      mode: state.mode,
      resolved: resolveMode(state.mode, !!(media && media.matches)),
      font: font.choice,
      fontScope: font.scope,
    };
  }

  function paint() {
    var now = current();
    var root = window.document.documentElement;
    root.setAttribute('data-theme', now.theme);
    root.setAttribute('data-mode', now.resolved);
    root.setAttribute('data-font', now.font || '');
    root.setAttribute('data-font-scope', now.fontScope);
    root.style.colorScheme = now.resolved;
    // The browser's bar in the page's colour, once the stylesheet that has it is there
    if (window.getComputedStyle) {
      var background = window.getComputedStyle(root).getPropertyValue('--c-background').trim();
      if (background) {
        var metas = window.document.querySelectorAll('meta[name="theme-color"]');
        for (var i = 0; i < metas.length; i++) metas[i].setAttribute('content', background);
      }
    }
    for (var j = 0; j < listeners.length; j++) listeners[j](now);
  }

  /**
   * A change of the theme, the mode or the font, shown as one cross-fade of the whole page (a view transition, the
   * old app's palette fade as one picture), not as every element's own colour fade: on a large session's dashboard
   * some 800 elements faded at once and dropped frames all the way. `theme-change` holds their fades off meanwhile
   * (app.css). Without view transitions or with reduced motion: painted at once, the elements' fades as before. A
   * change while one waits for its picture joins it (a login sets the theme and the font one after the other).
   */
  function change() {
    var document = window.document;
    if (!document.startViewTransition || (still && still.matches)) {
      paint();
      return;
    }
    if (waiting) return;
    var root = document.documentElement;
    changing++;
    waiting = true;
    root.classList.add('theme-change');
    var done = function () {
      // A second change while one shows skips the first: the class stays until the last one is through
      if (--changing === 0) root.classList.remove('theme-change');
    };
    var update = function () {
      waiting = false;
      paint();
    };
    try {
      var transition = document.startViewTransition(update);
      // A skipped one (a newer change, a hidden tab) rejects its `ready`: nothing to tell
      if (transition.ready) transition.ready.catch(function () {});
      transition.finished.then(done, done);
    } catch (e) {
      update();
      done();
    }
  }

  if (media) {
    var follow = function () {
      if (state.mode === 'auto') change();
    };
    if (media.addEventListener) media.addEventListener('change', follow);
    else if (media.addListener) media.addListener(follow);
  }
  // A choice made in another tab (this app's or the old one's)
  if (window.addEventListener) {
    window.addEventListener('storage', function (event) {
      if (event.key !== THEME_KEY && event.key !== FONT_KEY && event.key !== null) return;
      state = parseTheme(load(THEME_KEY));
      font = parseFont(load(FONT_KEY));
      change();
    });
  }

  window.randogeddonTheme = {
    parseTheme: parseTheme,
    parseFont: parseFont,
    resolveMode: resolveMode,
    /** The theme (its code), the mode as chosen and as it shows, the font's choice and scope. */
    get: current,
    /** Applies [theme] (its code) and [mode] and keeps them in this browser, as the old app does. */
    set: function (theme, mode) {
      state = {
        theme: CODE.test(theme) ? theme : DEFAULT_THEME,
        mode: MODES.indexOf(mode) >= 0 ? mode : 'auto',
      };
      save(THEME_KEY, state.theme + ':' + state.mode);
      change();
    },
    /** Applies the font's [choice] (`null`: the theme's) and [scope], and keeps them. */
    setFont: function (choice, scope) {
      font = {
        choice: choice && CODE.test(choice) ? choice : null,
        scope: SCOPES.indexOf(scope) >= 0 ? scope : 'auto',
      };
      save(FONT_KEY, (font.choice || '') + ':' + font.scope);
      change();
    },
    /**
     * The theme codes the app knows (`themes()` of `@randogeddon/shared`): a stored theme that isn't one of them shows
     * as the default theme, as the old app does (without storing it: the old app may know it).
     */
    known: function (ids) {
      if (ids.indexOf(state.theme) < 0) {
        state = { theme: DEFAULT_THEME, mode: state.mode };
        paint();
      }
    },
    /** Calls [listener] with `get()`'s answer on every change; answers the function that stops it. */
    subscribe: function (listener) {
      listeners.push(listener);
      return function () {
        var at = listeners.indexOf(listener);
        if (at >= 0) listeners.splice(at, 1);
      };
    },
  };
  paint();
})(window);

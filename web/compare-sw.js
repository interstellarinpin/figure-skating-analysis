// Offline support for Jump Compare only.
// Network-first for the app's own files (so updates show up whenever you're online),
// falling back to the cached copy at the rink with no signal. Every other request on
// the site is left alone.
const CACHE = "jump-compare-v1";
const APP_FILES = [
  "compare.html",
  "compare.webmanifest",
  "compare-icon-192.png",
  "compare-icon-512.png",
  "compare-apple-touch.png",
];
const APP_URLS = new Set(APP_FILES.map((f) => new URL(f, self.registration.scope).href));

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(APP_FILES)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith("jump-compare-") && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

function isFont(url) {
  return url.hostname === "fonts.googleapis.com" || url.hostname === "fonts.gstatic.com";
}

self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET") return;
  const url = new URL(e.request.url);
  const clean = url.origin + url.pathname;
  const isApp = APP_URLS.has(clean);
  if (!isApp && !isFont(url)) return; // not ours: let the browser handle it

  e.respondWith(
    fetch(e.request)
      .then((res) => {
        if (res && (res.ok || res.type === "opaque")) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(isApp ? clean : e.request, copy));
        }
        return res;
      })
      .catch(() => caches.match(isApp ? clean : e.request))
  );
});

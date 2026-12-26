// The old Flutter web build registered this worker. If a phone still has it,
// this version removes itself so the new app (sw.js) takes over.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    try { await self.registration.unregister(); } catch (e) { /* */ }
    const clients = await self.clients.matchAll({ type: "window" });
    clients.forEach(c => c.navigate && c.navigate(c.url));
  })());
});

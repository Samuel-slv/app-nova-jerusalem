// Desliga a cópia antiga do app que ficou guardada (cache do service worker) em quem abriu o
// endereço antigo (GitHub Pages). Apaga os caches, remove este service worker e leva a pessoa
// para o endereço oficial: https://nova-jerusalem.pages.dev
self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (event) {
  event.waitUntil((async function () {
    try {
      var chaves = await caches.keys();
      await Promise.all(chaves.map(function (k) { return caches.delete(k); }));
    } catch (e) { /* ignora */ }
    try { await self.registration.unregister(); } catch (e) { /* ignora */ }
    try {
      var janelas = await self.clients.matchAll({ type: 'window' });
      janelas.forEach(function (c) { try { c.navigate('https://nova-jerusalem.pages.dev/'); } catch (e) { /* ignora */ } });
    } catch (e) { /* ignora */ }
  })());
});

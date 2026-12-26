/* Service Worker: التثبيت والإشعارات. لا يخزن الصفحات حتى تظل البيانات والتحديثات حديثة */
self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (e) { e.waitUntil(self.clients.claim()); });
self.addEventListener('fetch', function (e) {
  if (e.request.mode === 'navigate') e.respondWith(fetch(e.request).catch(function () {
    return new Response('<meta charset="utf-8"><h2 dir="rtl">لا يوجد اتصال بالإنترنت</h2>', { headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  }));
});
self.addEventListener('push', function (e) {
  var d = {}; try { d = e.data.json(); } catch (x) {}
  e.waitUntil(self.registration.showNotification(d.title || 'منتجع حيالة', { body: d.body || '', icon: 'icons/192.png', dir: 'rtl', lang: 'ar', data: d.url || 'index.html' }));
});
self.addEventListener('notificationclick', function (e) {
  e.notification.close();
  e.waitUntil(self.clients.openWindow(new URL(e.notification.data, self.registration.scope).href));
});

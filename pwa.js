/* زر «تثبيت التطبيق» وزر «تفعيل الإشعارات» */
(function () {
  'use strict';
  if (!('serviceWorker' in navigator)) return;
  var head = document.head;
  head.insertAdjacentHTML('beforeend', '<link rel="manifest" href="manifest.webmanifest"><link rel="apple-touch-icon" href="icons/192.png"><meta name="theme-color" content="#0d3b7a">' +
    '<style>#pwaBox{position:fixed;left:12px;bottom:calc(env(safe-area-inset-bottom,0px) + 12px);z-index:9999;display:flex;flex-direction:column;gap:8px}#pwaBox button{font:700 14px Tajawal,sans-serif;border:0;border-radius:24px;padding:11px 16px;background:#0d3b7a;color:#fff;box-shadow:0 6px 18px #0004;cursor:pointer}@media print{#pwaBox{display:none}}</style>');
  navigator.serviceWorker.register('sw.js').catch(function () {});
  var box = document.createElement('div'); box.id = 'pwaBox'; box.dir = 'rtl'; document.body.appendChild(box);
  function button(text, fn) { var b = document.createElement('button'); b.textContent = text; b.onclick = function () { fn(b); }; box.appendChild(b); return b; }

  var installed = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  var ios = /iphone|ipad|ipod/i.test(navigator.userAgent);
  if (!installed) {
    if (ios) button('تثبيت التطبيق', function () { alert('من متصفح سفاري اضغط زر المشاركة، ثم «إضافة إلى الشاشة الرئيسية».'); });
    addEventListener('beforeinstallprompt', function (e) {
      e.preventDefault();
      button('تثبيت التطبيق', function (b) { e.prompt(); b.remove(); });
    });
  }

  function u8(s) { var r = atob((s + '==='.slice((s.length + 3) % 4)).replace(/-/g, '+').replace(/_/g, '/')); return Uint8Array.from(r, function (c) { return c.charCodeAt(0); }); }
  async function subscribe(db) {
    var reg = await navigator.serviceWorker.ready, sub = await reg.pushManager.getSubscription();
    if (!sub) {
      var k = await db.rpc('push_public_key'); if (k.error || !k.data) throw new Error('الإشعارات غير جاهزة');
      sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: u8(k.data) });
    }
    var j = sub.toJSON(), r = await db.rpc('push_save', { p_endpoint: j.endpoint, p_p256dh: j.keys.p256dh, p_auth: j.keys.auth });
    if (r.error) throw r.error;
  }
  addEventListener('load', async function () {
    var db = window.supabaseClient;
    if (!db || !('PushManager' in window) || !('Notification' in window)) return;
    if (!(await db.auth.getSession()).data.session) return;
    if (Notification.permission === 'granted') { subscribe(db).catch(console.warn); return; }
    if (Notification.permission === 'denied') return;
    button('تفعيل الإشعارات', async function (b) {
      try {
        if ((await Notification.requestPermission()) !== 'granted') return;
        await subscribe(db); b.remove();
        await db.functions.invoke('send-push', { body: { test: true } });
      } catch (e) { alert('تعذر تفعيل الإشعارات: ' + e.message); }
    });
  });
})();

/* القالب الموحد: قائمة جانبية وشريط علوي لكل صفحات النظام */
(function () {
  var page = location.pathname.split('/').pop().replace('.html', '') || 'index';
  var groups = [
    ['', '', [['index','table-cells-large','لوحة التحكم']]],
    ['الحجوزات','calendar-days',[['add-invoice','فاتورة جديدة'],['bookings','سجل الحجوزات'],['future','الحجوزات المستقبلية'],['reports-bookings','فلترة الحجوزات'],['website-requests','طلبات الموقع'],['properties','العقارات']]],
    ['العملاء','users',[['clients','العملاء'],['client-accounts','حسابات العملاء'],['client-payments','دفعات العملاء']]],
    ['المالية','wallet',[['expenses','المصاريف'],['purchases','فواتير المشتريات'],['payroll','رواتب العمال'],['bank-accounts','الحسابات البنكية'],['abuzeid','عمولة أبو زيد']]],
    ['المحاسبة','book',[['assets','الأصول'],['balance-sheet','الميزانية'],['period-closing','إقفال الفترات']]],
    ['التقارير','chart-line',[['annual-report','التقرير السنوي'],['reports-detailed','التقرير الكامل'],['reports-financial','التقارير المالية'],['analytics','تحليلات']]],
    ['', '', [['users','user-shield','إدارة المستخدمين'],['settings','gear','الإعدادات']]]];
  var title = 'منتجع حياله';
  function link(href, text, icon) { if (href === page) title = text; return '<a href="' + href + '.html"' + (href === page ? ' class="on"' : '') + '>' + (icon ? '<i class="fas fa-' + icon + '"></i>' : '') + text + '</a>'; }
  var menu = groups.map(function (g) {
    if (!g[0]) return g[2].map(function (l) { return link(l[0], l[2], l[1]); }).join('');
    var open = g[2].some(function (l) { return l[0] === page; });
    return '<details' + (open ? ' open' : '') + '><summary><i class="fas fa-' + g[1] + '"></i>' + g[0] + '</summary>' + g[2].map(function (l) { return link(l[0], l[1]); }).join('') + '</details>';
  }).join('');
  if (!document.querySelector('link[href*="font-awesome"],link[href*="fontawesome"]')) document.head.insertAdjacentHTML('beforeend', '<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.2/css/all.min.css">');
  document.body.insertAdjacentHTML('afterbegin', '<aside id="side" dir="rtl"><div class="brand"><img src="data:image/webp;base64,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" alt="">منتجع حياله</div><input id="find" placeholder="بحث في القائمة…">' + menu +
    '<a href="#" class="out" id="bye"><i class="fas fa-arrow-right-from-bracket"></i>تسجيل الخروج</a></aside>' +
    '<div id="top"><button id="burger" aria-label="القائمة"><i class="fas fa-bars"></i></button><b>' + title + '</b><span>' + new Date().toLocaleDateString('ar-EG', { weekday: 'long', day: 'numeric', month: 'long' }) + '</span><a class="cta" href="add-invoice.html">+ حجز جديد</a></div>');
  document.getElementById('burger').onclick = function (e) { e.stopPropagation(); document.body.classList.toggle('menu'); };
  document.addEventListener('click', function (e) { if (!e.target.closest('#side')) document.body.classList.remove('menu'); });
  document.getElementById('find').oninput = function () {
    var q = this.value.trim();
    document.querySelectorAll('#side a:not(.out)').forEach(function (a) { a.style.display = a.textContent.indexOf(q) < 0 ? 'none' : ''; });
    if (q) document.querySelectorAll('#side details').forEach(function (d) { d.open = true; });
  };
  document.getElementById('bye').onclick = async function (e) {
    e.preventDefault();
    try { if (window.supabaseClient) await window.supabaseClient.auth.signOut(); } finally { try { ['user','user_email','user_id','user_name','user_role','user_status'].forEach(function (k) { localStorage.removeItem(k); }); sessionStorage.clear(); } catch (x) {} location.href = 'login.html'; }
  };
})();

/* طي القائمة إلى أيقونات. تنطوي تلقائياً في صفحة الحجز الجديد */
(function () {
  var side = document.getElementById('side'); if (!side) return;
  var booking = !!document.querySelector('script[src^="app-shell"]') && /add-invoice(\.html)?$/.test(location.pathname);
  side.querySelectorAll('a, summary').forEach(function (el) { el.title = el.textContent.trim(); });
  var btn = document.createElement('button'); btn.type = 'button'; btn.id = 'mini'; btn.title = 'طي / توسيع القائمة'; btn.setAttribute('aria-label', 'طي القائمة'); btn.innerHTML = '<i class="fas fa-chevron-right"></i>';
  side.insertBefore(btn, side.querySelector('#find'));
  function set(on) { document.body.classList.toggle('mini', on); btn.firstChild.className = 'fas fa-chevron-' + (on ? 'left' : 'right'); setTimeout(function () { dispatchEvent(new Event('resize')); }, 300); }
  var saved = false; try { saved = localStorage.getItem('hayala_mini') === '1'; } catch (e) {}
  set(booking || saved);
  btn.onclick = function () {
    var on = !document.body.classList.contains('mini'); set(on);
    if (!booking) try { localStorage.setItem('hayala_mini', on ? '1' : '0'); } catch (e) {}
  };
  side.addEventListener('click', function (e) {
    var s = e.target.closest('summary');
    if (s && document.body.classList.contains('mini')) { e.preventDefault(); set(false); s.parentNode.open = true; }
  });
})();

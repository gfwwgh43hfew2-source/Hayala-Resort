/* القالب الموحد: قائمة جانبية وشريط علوي لكل صفحات النظام */
(function () {
  var page = location.pathname.split('/').pop().replace('.html', '') || 'index';
  var groups = [
    ['', '', [['index','table-cells-large','لوحة التحكم']]],
    ['الحجوزات','calendar-days',[['add-invoice','فاتورة جديدة'],['bookings','سجل الحجوزات'],['future','الحجوزات المستقبلية'],['reports-bookings','فلترة الحجوزات'],['website-requests','طلبات الموقع'],['properties','العقارات']]],
    ['العملاء','users',[['clients','العملاء'],['client-accounts','حسابات العملاء'],['client-payments','دفعات العملاء']]],
    ['المالية','wallet',[['expenses','المصاريف'],['payroll','رواتب العمال'],['bank-accounts','الحسابات البنكية'],['abuzeid','عمولة أبو زيد']]],
    ['المحاسبة','book',[['assets','الأصول'],['balance-sheet','الميزانية'],['period-closing','إقفال الفترات']]],
    ['التقارير','chart-line',[['reports-detailed','التقرير الكامل'],['reports-financial','التقارير المالية'],['analytics','تحليلات']]],
    ['', '', [['users','user-shield','إدارة المستخدمين']]]];
  var title = 'منتجع حياله';
  function link(href, text, icon) { if (href === page) title = text; return '<a href="' + href + '.html"' + (href === page ? ' class="on"' : '') + '>' + (icon ? '<i class="fas fa-' + icon + '"></i>' : '') + text + '</a>'; }
  var menu = groups.map(function (g) {
    if (!g[0]) return g[2].map(function (l) { return link(l[0], l[2], l[1]); }).join('');
    var open = g[2].some(function (l) { return l[0] === page; });
    return '<details' + (open ? ' open' : '') + '><summary><i class="fas fa-' + g[1] + '"></i>' + g[0] + '</summary>' + g[2].map(function (l) { return link(l[0], l[1]); }).join('') + '</details>';
  }).join('');
  if (!document.querySelector('link[href*="font-awesome"],link[href*="fontawesome"]')) document.head.insertAdjacentHTML('beforeend', '<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.2/css/all.min.css">');
  document.body.insertAdjacentHTML('afterbegin', '<aside id="side" dir="rtl"><div class="brand"><img src="icons/192.png" alt="">منتجع حياله</div><input id="find" placeholder="بحث في القائمة…">' + menu +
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

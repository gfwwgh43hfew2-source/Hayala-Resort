/* ضبط طباعة التقارير: A4 بالعرض، وكل جدول يتصغر ليدخل في عرض الصفحة */
(function () {
  var P = 'html.pf ';
  var css = '@page{size:A4 landscape;margin:8mm}' +
    P + ',' + P + 'body{width:1050px!important;min-width:0!important;margin:0!important;padding:0!important;height:auto!important;overflow:visible!important;background:#fff!important}' +
    P + '#side,' + P + '#top,' + P + '.sidebar,' + P + '.sidebar-overlay,' + P + '.mobile-nav-bottom,' + P + '.bar,' + P + '.filter-bar,' + P + '.report-tabs,' + P + '.toast-container,' + P + 'button,' + P + 'body>a,' + P + 'main>a{display:none!important}' +
    P + 'main,' + P + '.main-content,' + P + '.page-wrapper,' + P + '.container{width:100%!important;max-width:100%!important;margin:0!important;padding:0!important;overflow:visible!important}' +
    P + '#sheet,' + P + '.wrap,' + P + '.table-wrap,' + P + '.table-container,' + P + '.table-responsive,' + P + '.card{overflow:visible!important;max-height:none!important;box-shadow:none!important}' +
    P + 'table{width:100%!important;min-width:0!important}' +
    P + 'table th,' + P + 'table td{position:static!important;padding:4px 5px!important;min-width:0!important;font-size:11px!important}' +
    P + 'tfoot{display:table-row-group}' + P + 'tr{break-inside:avoid}' +
    P + '*{-webkit-print-color-adjust:exact;print-color-adjust:exact}';
  var style = document.createElement('style');
  function before() {
    style.textContent = css;
    document.head.appendChild(style);
    document.documentElement.classList.add('pf');
    document.querySelectorAll('table').forEach(function (t) {
      t.style.zoom = '';
      var w = t.scrollWidth;
      if (w > 1045) t.style.zoom = (1045 / w).toFixed(3);
    });
  }
  function after() {
    document.documentElement.classList.remove('pf');
    style.remove();
    document.querySelectorAll('table').forEach(function (t) { t.style.zoom = ''; });
  }
  window.addEventListener('beforeprint', before);
  window.addEventListener('afterprint', after);
})();

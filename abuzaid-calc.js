/* =========================================================
   abuzaid-calc.js — منطق عمولة أبو زيد بالسنوات مع ترحيل الرصيد
   ملف مشترك بين: abuzeid.html — index.html — reports-detailed.html
   لا يعتمد على أي مكتبة ولا يتصل بقاعدة البيانات؛ يحسب فقط.
   ---------------------------------------------------------
   القواعد:
   • صافي الفواتير (سنة) = مجموع (total − discount) للحجوزات التي تاريخ الدخول (check_in) لها داخل السنة.
     (العمولة تُوزَّع على سنة الإقامة لا سنة إصدار الفاتورة: كل الفواتير مسجلة 2026، ولو وُزّعت بتاريخ الفاتورة تصير عمولة 2027 صفرًا.)
   • المصروفات (سنة)     = مجموع (total أو amount) للمصروفات بتاريخ داخل السنة.
   • أساس العمولة        = الحد الأقصى بين صفر و(صافي الفواتير − المصروفات) — الخسارة لا تُرحَّل.
   • العمولة المستحقة    = أساس العمولة × النسبة.
   • المدفوع (سنة)       = مجموع دفعات أبو زيد بتاريخ الدفع داخل السنة.
   • الرصيد المرحّل      = مجموع (المستحق − المدفوع) لكل السنوات الأسبق.
   • المتبقي             = الرصيد المرحّل + المستحق (السنة) − المدفوع (السنة).
   ========================================================= */
(function (global) {
    'use strict';

    function num(v) {
        var n = parseFloat(v);
        return isNaN(n) ? 0 : n;
    }

    /* سنة أي تاريخ: 'YYYY-MM-DD' أو Date. يُقرأ النص مباشرة لتجنّب إزاحة المنطقة الزمنية. */
    function yearOf(value) {
        if (value === null || value === undefined || value === '') return null;
        var m = String(value).match(/^(\d{4})/);
        if (m) return parseInt(m[1], 10);
        var d = new Date(value);
        return isNaN(d.getTime()) ? null : d.getFullYear();
    }

    /* صافي الفاتورة = الإجمالي − الخصم (اتفاقية التطبيق) */
    function netOf(total, discount) {
        return num(total) - num(discount);
    }

    function inScope(dateValue, year, month) {
        if (yearOf(dateValue) !== year) return false;
        if (month === null || month === undefined || month === -1) return true;
        return monthOf(dateValue) === month;
    }

    /* مدخلات data:
         bookings: [{ date, total, discount }]   date = check_in (تاريخ الدخول)
         expenses: [{ date, amount }]            date = date
         payments: [{ date, amount }]            date = payment_date
         ratePercent: رقم مثل 20 (أي 20%)
       */
    function totalsIn(year, month, data) {
        month = (month === undefined) ? null : month;
        var invoices = 0, expenses = 0, paid = 0, count = 0;
        var i, list;

        list = data.bookings || [];
        for (i = 0; i < list.length; i++) {
            if (!inScope(list[i].date, year, month)) continue;
            invoices += netOf(list[i].total, list[i].discount);
            count += 1;
        }
        list = data.expenses || [];
        for (i = 0; i < list.length; i++) {
            if (!inScope(list[i].date, year, month)) continue;
            expenses += num(list[i].amount);
        }
        list = data.payments || [];
        for (i = 0; i < list.length; i++) {
            if (!inScope(list[i].date, year, month)) continue;
            paid += num(list[i].amount);
        }

        var base = Math.max(0, invoices - expenses);
        var due = base * (num(data.ratePercent) / 100);
        return {
            year: year,
            month: (month === null || month === undefined) ? null : month,
            invoices: invoices,
            expenses: expenses,
            base: base,
            due: due,
            paid: paid,
            balance: due - paid,
            count: count
        };
    }

    function yearTotals(year, data) {
        return totalsIn(year, null, data);
    }

    /* كل السنوات التي فيها أي حركة */
    function yearsOf(data) {
        var set = {}, i, y;
        var lists = [data.bookings || [], data.expenses || [], data.payments || []];
        for (var j = 0; j < lists.length; j++) {
            for (i = 0; i < lists[j].length; i++) {
                y = yearOf(lists[j][i].date);
                if (y) set[y] = true;
            }
        }
        return Object.keys(set).map(Number).sort(function (a, b) { return a - b; });
    }

    /* حالة سنة كاملة: مع الرصيد المرحّل من كل السنوات الأسبق */
    function yearStats(year, data) {
        var cur = yearTotals(year, data);
        var opening = 0;
        var years = yearsOf(data);
        var first = years.length ? Math.min(years[0], year) : year;
        for (var y = first; y < year; y++) {
            var t = yearTotals(y, data);
            opening += t.due - t.paid;
        }
        cur.opening = opening;
        cur.remaining = opening + cur.due - cur.paid;
        return settle(cur);
    }

    /* جدول كل السنوات مع الرصيد التراكمي بعد كل سنة */
    function yearTable(data, extraYears) {
        var years = yearsOf(data);
        (extraYears || []).forEach(function (y) {
            if (years.indexOf(y) === -1) years.push(y);
        });
        years.sort(function (a, b) { return a - b; });
        var running = 0;
        return years.map(function (y) {
            var t = yearTotals(y, data);
            t.opening = running;
            t.remaining = running + t.due - t.paid;
            running = t.remaining;
            return settle(t);
        });
    }

    /* عرض التصفية: المقدَّم من سنة سابقة يُحسب مسدَّدًا، ولا يظهر رصيد سالب */
    function settle(r) {
        r.left = r.remaining > 0.005 ? r.remaining : 0;
        r.excess = r.remaining < -0.005 ? -r.remaining : 0;
        r.credit = Math.max(0, -r.opening);
        r.debt = Math.max(0, r.opening);
        r.settled = Math.max(0, r.due + r.debt - r.left);
        r.closed = !r.left && r.due + r.debt > 0;
        return r;
    }

    global.AbuZaidCalc = {
        num: num,
        yearOf: yearOf,
        netOf: netOf,
        totalsIn: totalsIn,
        yearTotals: yearTotals,
        yearsOf: yearsOf,
        yearStats: yearStats,
        yearTable: yearTable
    };
})(typeof window !== 'undefined' ? window : this);

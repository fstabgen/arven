.pragma library

// ---------- раскладка ru <-> en ----------
var EN = "qwertyuiop[]asdfghjkl;'zxcvbnm,./`";
var RU = "йцукенгшщзхъфывапролджэячсмитьбю.ё";

function layoutSwap(s) {
    var low = s.toLowerCase();
    var hasCyr = /[а-яё]/.test(low);
    var from = hasCyr ? RU : EN, to = hasCyr ? EN : RU;
    var out = "";
    for (var i = 0; i < low.length; i++) {
        var k = from.indexOf(low[i]);
        out += k >= 0 ? to[k] : low[i];
    }
    return out;
}

// ---------- калькулятор ----------
function calc(src) {
    var s = (src || "").trim().toLowerCase();
    if (!s) return null;
    s = s.replace(/×|х(?=\s*[\d(])/g, "*").replace(/÷|:/g, "/").replace(/,/g, ".");
    if (!/^[0-9a-z+\-*\/^%().\s]+$/.test(s)) return null;
    if (!/[+\-*\/^%]|[a-z]\s*\(/.test(s)) return null; // одно число / слово — не выражение

    var pos = 0;
    function ws() { while (pos < s.length && s[pos] === " ") pos++; }
    function fail() { throw 0; }
    var FN = { sqrt: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan,
               log: Math.log10, ln: Math.log, abs: Math.abs };
    var CONST = { pi: Math.PI, e: Math.E };

    function primary() {
        ws();
        var m;
        if (s[pos] === "(") {
            pos++; var v = expr(); ws();
            if (s[pos] !== ")") fail();
            pos++; return v;
        }
        m = /^\d*\.?\d+(e[+-]?\d+)?|^\d+\./.exec(s.slice(pos));
        if (m) { pos += m[0].length; return parseFloat(m[0]); }
        m = /^[a-z]+/.exec(s.slice(pos));
        if (m) {
            var name = m[0]; pos += name.length; ws();
            if (name in CONST) return CONST[name];
            if (name in FN && s[pos] === "(") {
                pos++; var a = expr(); ws();
                if (s[pos] !== ")") fail();
                pos++; return FN[name](a);
            }
        }
        fail();
    }
    function postfix() {
        var v = primary(); ws();
        while (s[pos] === "%") { v /= 100; pos++; ws(); }
        return v;
    }
    function unary() {
        ws();
        if (s[pos] === "-") { pos++; return -unary(); }
        if (s[pos] === "+") { pos++; return unary(); }
        return power();
    }
    function power() {
        var b = postfix(); ws();
        if (s[pos] === "^") { pos++; return Math.pow(b, unary()); }
        return b;
    }
    function term() {
        var v = unary(); ws();
        while (s[pos] === "*" || s[pos] === "/") {
            var op = s[pos++]; var r = unary();
            v = op === "*" ? v * r : v / r; ws();
        }
        return v;
    }
    function expr() {
        var v = term(); ws();
        while (s[pos] === "+" || s[pos] === "-") {
            var op = s[pos++]; var r = term();
            v = op === "+" ? v + r : v - r; ws();
        }
        return v;
    }
    try {
        var res = expr(); ws();
        if (pos !== s.length || !isFinite(res)) return null;
        return String(parseFloat(res.toPrecision(12)));
    } catch (e) { return null; }
}

// ---------- конвертер единиц ----------
var UNITS = {
    "мм": ["length", 0.001], "миллиметр": ["length", 0.001], "миллиметра": ["length", 0.001], "миллиметров": ["length", 0.001],
    "см": ["length", 0.01], "сантиметр": ["length", 0.01], "сантиметра": ["length", 0.01], "сантиметров": ["length", 0.01],
    "м": ["length", 1], "метр": ["length", 1], "метра": ["length", 1], "метров": ["length", 1],
    "км": ["length", 1000], "километр": ["length", 1000], "километра": ["length", 1000], "километров": ["length", 1000],
    "дюйм": ["length", 0.0254], "дюйма": ["length", 0.0254], "дюймов": ["length", 0.0254], "in": ["length", 0.0254], "inch": ["length", 0.0254],
    "фут": ["length", 0.3048], "фута": ["length", 0.3048], "футов": ["length", 0.3048], "ft": ["length", 0.3048],
    "ярд": ["length", 0.9144], "ярда": ["length", 0.9144], "ярдов": ["length", 0.9144], "yd": ["length", 0.9144],
    "миля": ["length", 1609.344], "мили": ["length", 1609.344], "миль": ["length", 1609.344], "mi": ["length", 1609.344],
    "мг": ["mass", 1e-6], "миллиграмм": ["mass", 1e-6],
    "г": ["mass", 0.001], "грамм": ["mass", 0.001], "грамма": ["mass", 0.001], "граммов": ["mass", 0.001],
    "кг": ["mass", 1], "килограмм": ["mass", 1], "килограмма": ["mass", 1], "килограммов": ["mass", 1],
    "т": ["mass", 1000], "тонна": ["mass", 1000], "тонны": ["mass", 1000], "тонн": ["mass", 1000],
    "фунт": ["mass", 0.45359237], "фунта": ["mass", 0.45359237], "фунтов": ["mass", 0.45359237], "lb": ["mass", 0.45359237], "lbs": ["mass", 0.45359237],
    "унция": ["mass", 0.028349523125], "унции": ["mass", 0.028349523125], "унций": ["mass", 0.028349523125], "oz": ["mass", 0.028349523125],
    "б": ["data", 1], "байт": ["data", 1], "байта": ["data", 1], "байтов": ["data", 1],
    "кб": ["data", 1024], "kb": ["data", 1024], "мб": ["data", 1048576], "mb": ["data", 1048576],
    "гб": ["data", 1073741824], "gb": ["data", 1073741824], "тб": ["data", 1099511627776], "tb": ["data", 1099511627776],
    "м/с": ["speed", 1], "км/ч": ["speed", 1 / 3.6], "миль/ч": ["speed", 0.44704], "mph": ["speed", 0.44704]
};
var TEMPS = {
    "c": "C", "ц": "C", "с": "C", "цельсий": "C", "цельсия": "C", "градус": "C",
    "f": "F", "ф": "F", "фаренгейт": "F", "фаренгейта": "F",
    "k": "K", "к": "K", "кельвин": "K", "кельвинов": "K"
};

function convert(src) {
    var s = String(src || "").trim().toLowerCase().replace(/,/g, ".");
    var m = /^(-?\d+(?:\.\d+)?)\s*([a-zа-яё\/]+)\s*(?:в|во|to|->|=>)\s*([a-zа-яё\/]+)\.?$/.exec(s);
    if (!m) return null;
    var value = parseFloat(m[1]), from = m[2], to = m[3];
    var result;
    if ((from in TEMPS) && (to in TEMPS)) {
        var a = TEMPS[from], b = TEMPS[to];
        var c = a === "C" ? value : a === "F" ? (value - 32) * 5 / 9 : value - 273.15;
        result = b === "C" ? c : b === "F" ? c * 9 / 5 + 32 : c + 273.15;
    } else {
        var fa = UNITS[from], fb = UNITS[to];
        if (!fa || !fb || fa[0] !== fb[0]) return null;
        result = value * fa[1] / fb[1];
    }
    if (!isFinite(result)) return null;
    return String(parseFloat(result.toPrecision(10))) + " " + to;
}

// ---------- поиск приложений ----------
function subseq(q, t) {
    var j = 0;
    for (var i = 0; i < t.length && j < q.length; i++) if (t[i] === q[j]) j++;
    return j === q.length;
}

function textScore(q, t) {
    if (!t) return 0;
    t = t.toLowerCase();
    if (t === q) return 100;
    if (t.indexOf(q) === 0) return 85;
    var words = t.split(/[\s\-_.]+/);
    for (var i = 0; i < words.length; i++) if (words[i].indexOf(q) === 0) return 70;
    if (t.indexOf(q) >= 0) return 50;
    if (q.length >= 3 && subseq(q, t)) return 25;
    return 0;
}

function itemScore(q, it) {
    return Math.max(textScore(q, it.name), textScore(q, it.id) * 0.8,
                    textScore(q, it.generic) * 0.6, textScore(q, it.keywords) * 0.5);
}

// ---------- частота запусков ----------
// usage: { id: { n: сколько раз, t: когда последний раз, мс } }
var DAY = 86400000;

// Прибавка не больше 29: частая программа обгоняет равных,
// но случайное совпадение букв не обгоняет точное начало названия.
function boost(usage, id, now) {
    var u = usage && usage[id];
    if (!u) return 0;
    var age = (now - u.t) / DAY;
    var fresh = age < 7 ? 1 : age < 30 ? 0.7 : 0.4;
    return Math.min(29, 8 * Math.log(1 + u.n) / Math.LN2) * fresh;
}

function frequent(items, usage, limit, now) {
    return items.filter(function (it) { return boost(usage, it.id, now) > 0; })
        .sort(function (a, b) { return usage[b.id].n - usage[a.id].n || usage[b.id].t - usage[a.id].t; })
        .slice(0, limit);
}

function remember(usage, id, now) {
    var next = JSON.parse(JSON.stringify(usage || {}));
    next[id] = { n: (next[id] ? next[id].n : 0) + 1, t: now };
    return next;
}

// items: [{name, generic, id, keywords, ...}]. Ищет по запросу и по его «переключённой» раскладке.
function rank(query, items, limit, usage, now) {
    var q1 = query.trim().toLowerCase();
    var q2 = layoutSwap(q1);
    var res = [];
    for (var i = 0; i < items.length; i++) {
        var sc = Math.max(itemScore(q1, items[i]), q2 !== q1 ? itemScore(q2, items[i]) : 0);
        if (sc > 0) res.push({ s: sc + boost(usage, items[i].id, now), it: items[i] });
    }
    res.sort(function (a, b) { return b.s - a.s || a.it.name.localeCompare(b.it.name); });
    return res.slice(0, limit || 30).map(function (r) { return r.it; });
}

function sortByName(items) {
    return items.slice().sort(function (a, b) { return a.name.localeCompare(b.name); });
}


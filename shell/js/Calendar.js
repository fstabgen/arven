.pragma library

// Календарь: чистая арифметика дат без Qt, чтобы её можно было проверить в node.

var MONTHS = ["январь", "февраль", "март", "апрель", "май", "июнь",
              "июль", "август", "сентябрь", "октябрь", "ноябрь", "декабрь"]
var MONTHS_GEN = ["января", "февраля", "марта", "апреля", "мая", "июня",
                  "июля", "августа", "сентября", "октября", "ноября", "декабря"]
var WEEKDAYS = ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]

function pad(n) { return (n < 10 ? "0" : "") + n }

// дата в виде 2027-01-31 по местному времени
function key(date) {
    return date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate())
}

function today(now) {
    var date = now || new Date()
    return { text: key(date), year: date.getFullYear(), month: date.getMonth(), day: date.getDate() }
}

// сетка месяца с понедельника: 42 клетки, в каждой день, дата и свой ли это месяц
function grid(year, month) {
    var first = new Date(year, month, 1)
    var offset = (first.getDay() + 6) % 7
    var cells = []
    for (var i = 0; i < 42; i++) {
        var day = new Date(year, month, 1 - offset + i)
        cells.push({ day: day.getDate(), date: key(day), current: day.getMonth() === month })
    }
    return cells
}

function title(year, month) {
    return MONTHS[month] + " " + year
}

// «сегодня», «завтра», иначе «31 января» и год, если он другой
function dayLabel(text, todayText) {
    if (text === todayText) return "сегодня"
    var parts = text.split("-")
    var t = todayText.split("-")
    var tomorrow = new Date(Number(t[0]), Number(t[1]) - 1, Number(t[2]) + 1)
    if (text === key(tomorrow)) return "завтра"
    var month = Number(parts[1]) - 1
    var tail = Number(parts[0]) === Number(t[0]) ? "" : " " + parts[0]
    return Number(parts[2]) + " " + (MONTHS_GEN[month] || parts[1]) + tail
}

function validDate(text) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(text))) return false
    var parts = text.split("-")
    var date = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
    return key(date) === text
}

function validTime(text) {
    return text === "" || /^([01]?\d|2[0-3]):[0-5]\d$/.test(text)
}

function compare(a, b) {
    var left = a.date + " " + (a.time || "99:99")
    var right = b.date + " " + (b.time || "99:99")
    return left < right ? -1 : left > right ? 1 : 0
}

// события выбранного дня по времени
function eventsOn(events, date) {
    return (events || []).filter(function (event) { return event.date === date })
        .slice().sort(function (a, b) { return compare(a, b) })
}

// ближайшие события начиная с todayText, не больше limit
function upcoming(events, todayText, limit) {
    return (events || []).filter(function (event) {
        return validDate(event.date) && event.date >= todayText
    }).slice().sort(compare).slice(0, limit || 5)
}

// добавляет событие; при ошибке возвращает null
function add(events, name, date, time) {
    var title = String(name || "").trim()
    var when = String(time || "").trim()
    if (!title || title.length > 120 || !validDate(date) || !validTime(when)) return null
    return (events || []).concat([{ title: title, date: date, time: when }]).sort(compare)
}

// удаляет событие по совпадению полей; возвращает новый список
function remove(events, event) {
    var list = (events || []).slice()
    var at = list.findIndex(function (item) {
        return item === event || (item.date === event.date && item.title === event.title && item.time === event.time)
    })
    if (at >= 0) list.splice(at, 1)
    return list
}

// точки под датами, где есть события
function marks(events) {
    var found = Object.create(null)
    ;(events || []).forEach(function (event) { found[event.date] = true })
    return found
}

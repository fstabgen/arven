.pragma library

// Звук события: короткая команда для sh, которая играет системный звук уведомления.
// Громкость 0..100 подставляется в paplay или pw-play; если проигрывателя или файла нет, просто тишина.
function command(volume) {
    var level = Math.max(0, Math.min(100, Number(volume) || 0))
    if (level <= 0) return ""
    var pa = Math.round(level * 655.36)
    var pw = (level / 100).toFixed(2)
    return 'for f in /usr/share/sounds/freedesktop/stereo/message-new-instant.oga '
        + '/usr/share/sounds/freedesktop/stereo/bell.oga /usr/share/sounds/freedesktop/stereo/complete.oga '
        + '/usr/share/sounds/alsa/Front_Center.wav; do [ -f "$f" ] || continue; '
        + 'if command -v paplay >/dev/null 2>&1; then paplay --volume=' + pa + ' "$f" && break; '
        + 'elif command -v pw-play >/dev/null 2>&1; then pw-play --volume=' + pw + ' "$f" && break; '
        + 'elif command -v aplay >/dev/null 2>&1; then aplay -q "$f" && break; fi; done'
}

// приложение в списке «без звука»
function muted(settings, app) {
    if (!settings || !settings.sound) return false
    var name = String(app || "").trim().toLowerCase()
    if (!name) return false
    var list = settings.sound.muted_apps || []
    return list.some(function (item) { return String(item).trim().toLowerCase() === name })
}

// готово ли событие для звука
function want(settings, app) {
    if (!settings || !settings.sound) return false
    if (muted(settings, app)) return false
    return settings.sound.events === true && Number(settings.sound.volume) > 0
}

// «не беспокоить»: включено вручную или попадает в расписание (минуты от полуночи)
function quiet(notes, minutes) {
    if (!notes) return false
    if (notes.quiet === true) return true
    if (notes.schedule !== true) return false
    function parse(text) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(text || ""))
        if (!m) return null
        var value = Number(m[1]) * 60 + Number(m[2])
        return value >= 0 && value < 1440 ? value : null
    }
    var from = parse(notes.from), to = parse(notes.to)
    if (from === null || to === null || from === to) return false
    minutes = ((Number(minutes) % 1440) + 1440) % 1440
    return from < to ? minutes >= from && minutes < to : minutes >= from || minutes < to
}

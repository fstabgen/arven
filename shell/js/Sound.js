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

// готово ли событие для звука
function want(settings) {
    if (!settings || !settings.sound) return false
    return settings.sound.events === true && Number(settings.sound.volume) > 0
}

.pragma library
// Разбор вывода nmcli и bluetoothctl.

// nmcli -t экранирует ":" и "\" обратной косой чертой
function fields(line) {
    const out = [""]
    for (let i = 0; i < line.length; i++) {
        if (line[i] === "\\" && i + 1 < line.length) out[out.length - 1] += line[++i]
        else if (line[i] === ":") out.push("")
        else out[out.length - 1] += line[i]
    }
    return out
}

// строки IN-USE:SIGNAL:SECURITY:SSID; одна сеть на имя, подключённая и сильные сверху
function networks(text) {
    const found = {}
    for (const line of text.split("\n")) {
        const [use, signal, security, ssid] = fields(line)
        if (!ssid) continue
        const item = { ssid: ssid, active: use === "*", signal: Number(signal), secure: security !== "" && security !== "--" }
        const old = found[ssid]
        if (!old || item.active || (!old.active && item.signal > old.signal)) found[ssid] = item
    }
    return Object.values(found).sort((a, b) => (b.active - a.active) || (b.signal - a.signal))
}

// строки "Device AA:BB:CC:DD:EE:FF Имя"
function devices(text) {
    const out = []
    for (const line of text.split("\n")) {
        const match = /^Device ([0-9A-F]{2}(?::[0-9A-F]{2}){5}) (.*)$/i.exec(line.trim())
        if (match) out.push({ mac: match[1], name: match[2] })
    }
    return out
}

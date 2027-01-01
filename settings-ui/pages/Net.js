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

// строки IN-USE:SIGNAL:SECURITY:SSID[:RATE:FREQ]; одна сеть на имя, подключённая и сильные сверху
function networks(text) {
    const found = {}
    for (const line of text.split("\n")) {
        const [use, signal, security, ssid, rate, frequency] = fields(line)
        if (!ssid) continue
        const item = { ssid: ssid, active: use === "*", signal: Number(signal), secure: security !== "" && security !== "--",
                       rate: rate || "", frequency: frequency || "" }
        const old = found[ssid]
        if (!old || item.active || (!old.active && item.signal > old.signal)) found[ssid] = item
    }
    return Object.values(found).sort((a, b) => (b.active - a.active) || (b.signal - a.signal))
}

// строки TYPE:STATE:DEVICE:CONNECTION; подключённое устройство важнее остальных того же типа
function links(text) {
    const out = { wifi: null, wired: null }
    for (const line of text.split("\n")) {
        const [type, state, device, connection] = fields(line)
        const key = type === "wifi" ? "wifi" : type === "ethernet" ? "wired" : ""
        if (key && (!out[key] || state.startsWith("connected")))
            out[key] = { device: device, state: state, connection: connection }
    }
    return out
}

// строки вида "IP4.ADDRESS[1]:192.168.1.5/24" из nmcli device show
function details(text) {
    const found = { address: [], gateway: [], dns: [] }
    for (const line of text.split("\n")) {
        const match = /^IP4\.(ADDRESS|GATEWAY|DNS)(?:\[\d+\])?:(.+)$/.exec(line.trim())
        if (match && match[2] !== "--") found[match[1].toLowerCase()].push(match[2])
    }
    return { address: found.address.join(", "), gateway: found.gateway.join(", "), dns: found.dns.join(", ") }
}

// имена сохранённых Wi-Fi из строк NAME:TYPE
function saved(text) {
    return text.split("\n").map(fields).filter(row => row[1] === "802-11-wireless").map(row => row[0])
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

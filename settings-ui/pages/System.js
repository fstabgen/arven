.pragma library

// Названия железа из /proc/cpuinfo и lspci длинные и шумные: оставляем суть.

function cpu(name) {
    return (name || "")
        .replace(/\((R|TM)\)/gi, "")
        .replace(/\s*@\s*[\d.]+\s*[GM]Hz/i, "")
        .replace(/\b\d+(st|nd|rd|th) Gen /i, "")
        .replace(/\s+with Radeon.*$/i, "")
        .replace(/\s+\d+-Core Processor|\s+Processor\b|\s+CPU\b/g, "")
        .replace(/\s+/g, " ").trim()
}

// "Intel Corporation Comet Lake-U GT2 [UHD Graphics] (rev 02)" -> "Intel UHD Graphics"
function gpu(line) {
    const clean = (line || "").replace(/\s*\((rev|prog-if)[^)]*\)/g, "").trim()
    const vendors = [["NVIDIA", /^NVIDIA Corporation\s*/], ["AMD", /^Advanced Micro Devices, Inc\.\s*(\[AMD\/ATI\])?\s*/],
                     ["Intel", /^Intel Corporation\s*/]]
    for (const [short, prefix] of vendors) {
        if (!prefix.test(clean)) continue
        const model = clean.replace(prefix, "")
        const market = model.match(/\[([^\]]+)\]/)      // в скобках то имя, что на коробке
        return short + " " + (market ? market[1] : model)
    }
    return clean
}

// строки вида ключ=значение; gpu= может быть несколько
function parse(text) {
    const found = {}
    const cards = []
    for (const line of text.split("\n")) {
        const at = line.indexOf("=")
        if (at < 1) continue
        const key = line.slice(0, at), value = line.slice(at + 1).trim()
        if (key === "gpu") cards.push(gpu(value))
        else found[key] = key === "cpu" ? cpu(value) : value
    }
    found.gpu = cards.join("\n")
    return found
}

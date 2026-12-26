"""Диски и план разметки. Здесь ничего не пишется на диск: только чтение lsblk и расчёты.

План — это отредактированная копия диска. Команды получаются из разницы с тем, что
на диске сейчас, поэтому отменить изменения значит просто взять диск заново.
"""
import copy
import json
import re
import subprocess

MiB = 1024 ** 2
GiB = 1024 ** 3
MIN_ROOT = 15 * GiB
MIN_ESP = 200 * MiB
ROOMY_ESP = 500 * MiB            # для systemd-boot: ядра и initramfs лежат прямо в EFI
MOUNTS = ("/", "/home", "efi", "swap")
FORMATS = ("ext4", "btrfs", "fat32", "swap")
TYPE_CODES = {"/": "8300", "/home": "8300", "efi": "ef00", "swap": "8200", None: "8300"}
PT_ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"


class PlanError(ValueError):
    pass


def human(size):
    if size >= GiB:
        return "%.1f ГБ" % (size / GiB)
    return "%d МБ" % (size // MiB)


def parse_size(text, limit):
    """«512M», «20G», «20» (гигабайты); пустая строка — всё свободное место."""
    text = text.strip().replace(",", ".").upper()
    if not text:
        return limit
    match = re.fullmatch(r"(\d+(?:\.\d+)?)\s*([MМGГ]?)[BБ]?", text)
    if not match:
        raise PlanError("Размер пишется так: 512M, 20G или пусто — всё место")
    size = int(float(match.group(1)) * (MiB if match.group(2) in ("M", "М") else GiB))
    size -= size % MiB
    if size < MiB:
        raise PlanError("Слишком маленький раздел")
    # «всё место» часто набирают округлённым числом
    if size > limit + GiB // 10:
        raise PlanError("Свободно только " + human(limit))
    return min(size, limit)


def parse_lsblk(data):
    disks = []
    for node in data["blockdevices"]:
        if node.get("type") != "disk" or node.get("ro") or not node.get("size"):
            continue
        if re.match(r"/dev/(loop|ram|zram|fd|sr)", node["path"]):
            continue
        children = node.get("children") or []
        busy = any(any(item.get("mountpoints") or []) for item in [node] + children)
        disk = {
            "path": node["path"], "size": int(node["size"]), "sector": int(node.get("log-sec") or 512),
            "model": (node.get("model") or "").strip(), "removable": bool(node.get("rm")),
            "table": node.get("pttype"), "wipe": False,
            # смонтированный диск — это обычно сама флешка с установщиком
            "busy": busy, "parts": [],
        }
        for child in children:
            if child.get("type") != "part":
                continue
            number = re.search(r"(\d+)$", child["path"])
            disk["parts"].append({
                "num": int(number.group(1)), "path": child["path"],
                # START всегда в секторах по 512 байт
                "start": int(child["start"]) * 512, "size": int(child["size"]),
                "fs": child.get("fstype"), "label": child.get("label") or "",
                "esp": (child.get("parttype") or "").lower() == PT_ESP,
                "new": False, "format": None, "mount": None,
            })
        disk["parts"].sort(key=lambda part: part["start"])
        disks.append(disk)
    return disks


def scan():
    columns = "PATH,TYPE,SIZE,FSTYPE,LABEL,MOUNTPOINTS,PTTYPE,PARTTYPE,START,LOG-SEC,RM,RO,MODEL"
    result = subprocess.run(["lsblk", "--json", "--bytes", "--output", columns],
                            capture_output=True, text=True, check=True)
    return parse_lsblk(json.loads(result.stdout))


def editable(disk):
    """None, если диск можно менять, иначе причина."""
    if disk["busy"]:
        return "занят системой (смонтирован)"
    if not disk["wipe"] and disk["table"] != "gpt":
        return "нужна новая таблица GPT" if disk["table"] in (None, "dos") else "таблица %s" % disk["table"]
    return None


def free_regions(disk):
    """[(начало, размер)] — куда можно поставить раздел, по границам 1 МиБ."""
    end = (disk["size"] - MiB) // MiB * MiB      # в конце диска лежит копия GPT
    cursor, regions = MiB, []
    for part in sorted(disk["parts"], key=lambda item: item["start"]) + [{"start": end, "size": 0}]:
        start = -(-cursor // MiB) * MiB
        stop = min(part["start"], end) // MiB * MiB
        if stop - start >= MiB:
            regions.append((start, stop - start))
        cursor = max(cursor, part["start"] + part["size"])
    return regions


def new_table(disk):
    disk.update(wipe=True, parts=[])


def create(disk, start, size):
    used = {part["num"] for part in disk["parts"]}
    num = next(n for n in range(1, 129) if n not in used)
    joint = "p" if disk["path"][-1].isdigit() else ""
    part = {"num": num, "path": "%s%s%d" % (disk["path"], joint, num), "start": start, "size": size,
            "fs": None, "label": "", "esp": False, "new": True, "format": None, "mount": None}
    disk["parts"].append(part)
    disk["parts"].sort(key=lambda item: item["start"])
    return part


def delete(disk, part):
    disk["parts"].remove(part)


def fs_after(part):
    return part["format"] or part["fs"]


def set_format(part, fs):
    part["format"] = fs
    if fs is None and part["mount"] == "/":
        part["mount"] = None


def assign(disks, part, mount):
    """Назначает точку монтирования; у других разделов такую же снимает."""
    if mount is not None:
        for disk in disks:
            for other in disk["parts"]:
                if other is not part and other["mount"] == mount:
                    other["mount"] = None
    part["mount"] = mount
    fs = fs_after(part)
    if mount == "/" and part["format"] not in ("ext4", "btrfs"):
        part["format"] = "ext4"                  # корень всегда форматируется
    elif mount == "/home" and fs not in ("ext4", "btrfs"):
        part["format"] = "ext4"
    elif mount == "efi" and fs not in ("vfat", "fat32"):
        part["format"] = "fat32"                 # готовый EFI (например, от Windows) не трогаем
    elif mount == "swap" and fs != "swap":
        part["format"] = "swap"


def originals(disk, before):
    return {part["num"]: part for part in before["parts"]} if not disk["wipe"] else {}


def changed(disk, before):
    return disk["wipe"] or any(p["new"] or p["format"] for p in disk["parts"]) \
        or {p["num"] for p in disk["parts"] if not p["new"]} != {p["num"] for p in before["parts"]}


def problems(disks, loader):
    """Что мешает поставить систему по этому плану."""
    parts = [part for disk in disks for part in disk["parts"]]
    by_mount = {part["mount"]: part for part in parts if part["mount"]}
    found = []
    root, efi = by_mount.get("/"), by_mount.get("efi")
    if not root:
        found.append("Не назначен раздел для /")
    elif root["size"] < MIN_ROOT:
        found.append("Для / нужно не меньше " + human(MIN_ROOT))
    if not efi:
        found.append("Не назначен EFI-раздел")
    else:
        if efi["size"] < MIN_ESP:
            found.append("EFI-раздел меньше " + human(MIN_ESP))
        if fs_after(efi) not in ("vfat", "fat32"):
            found.append("EFI-раздел должен быть в FAT32")
        if not efi["new"] and not efi["esp"]:
            found.append("%s не помечен как EFI: создайте раздел заново" % efi["path"])
    if loader not in ("grub", "systemd-boot"):
        found.append("Не выбран загрузчик")
    return found


def warnings(disks, before, loader=None):
    """Что будет потеряно и что может пойти не так."""
    found = []
    if loader == "systemd-boot":
        found += ["EFI-раздел %s всего %s: ядрам может не хватить места, надёжнее GRUB" % (p["path"], human(p["size"]))
                  for disk in disks for p in disk["parts"] if p["mount"] == "efi" and p["size"] < ROOMY_ESP]
    for disk, old in zip(disks, before):
        kept = {part["num"]: part for part in disk["parts"] if not part["new"]}
        for part in old["parts"]:
            now = kept.get(part["num"])
            if now and not now["format"]:
                continue
            name = part["fs"] or "без файловой системы"
            note = " — возможно, это Windows" if part["fs"] in ("ntfs", "BitLocker") else ""
            if part["esp"]:
                note = " — это EFI, без него другие системы не загрузятся"
            found.append("%s (%s, %s) будет стёрт%s" % (part["path"], name, human(part["size"]), note))
    return found


def commands(disks, before, loader):
    """Команды в порядке выполнения. Установщик их пока только показывает."""
    table, fill, mounts = [], [], {}
    for disk, old in zip(disks, before):
        if not changed(disk, old) and not any(p["mount"] for p in disk["parts"]):
            continue
        sector = disk["sector"]
        if disk["wipe"]:
            table.append(["sgdisk", "--zap-all", disk["path"]])
            table.append(["sgdisk", "--clear", disk["path"]])
        else:
            kept = {part["num"] for part in disk["parts"] if not part["new"]}
            table += [["sgdisk", "-d", str(n), disk["path"]] for n in originals(disk, old) if n not in kept]
        for part in disk["parts"]:
            if part["new"]:
                first = part["start"] // sector
                last = (part["start"] + part["size"]) // sector - 1
                table.append(["sgdisk", "-n", "%d:%d:%d" % (part["num"], first, last),
                              "-t", "%d:%s" % (part["num"], TYPE_CODES[part["mount"]]), disk["path"]])
        if changed(disk, old):
            table.append(["partprobe", disk["path"]])
        for part in disk["parts"]:
            mkfs = {"ext4": ["mkfs.ext4", "-F"], "btrfs": ["mkfs.btrfs", "-f"],
                    "fat32": ["mkfs.fat", "-F", "32"], "swap": ["mkswap"]}
            if part["format"]:
                fill.append(mkfs[part["format"]] + [part["path"]])
            if part["mount"]:
                mounts[part["mount"]] = part["path"]
    # systemd-boot читает ядра только из самого EFI-раздела
    efi_point = "/boot" if loader == "systemd-boot" else "/boot/efi"
    result = table + fill
    if "/" in mounts:
        result.append(["mount", mounts["/"], "/mnt"])
    for key, point in (("/home", "/home"), ("efi", efi_point)):
        if key in mounts:
            result.append(["mount", "--mkdir", mounts[key], "/mnt" + point])
    if "swap" in mounts:
        result.append(["swapon", mounts["swap"]])
    return result


def snapshot(disks):
    return copy.deepcopy(disks)


def demo():
    """Выдуманные диски: один с Windows, один пустой и сама флешка."""
    def part(num, start, size, fs, label="", esp=False):
        return {"type": "part", "path": "/dev/nvme0n1p%d" % num, "start": start // 512, "size": size,
                "fstype": fs, "label": label, "parttype": PT_ESP if esp else None}
    return parse_lsblk({"blockdevices": [
        {"type": "disk", "path": "/dev/nvme0n1", "size": 476 * GiB, "pttype": "gpt", "model": "Demo SSD",
         "children": [part(1, MiB, 260 * MiB, "vfat", "SYSTEM", True),
                      part(2, 261 * MiB, 200 * GiB, "ntfs", "Windows")]},
        {"type": "disk", "path": "/dev/sda", "size": 120 * GiB, "pttype": None, "model": "Пустой диск"},
        {"type": "disk", "path": "/dev/sdb", "size": 16 * GiB, "pttype": "dos", "rm": True, "model": "Флешка",
         "children": [{"type": "part", "path": "/dev/sdb1", "start": 2048, "size": 15 * GiB,
                       "fstype": "iso9660", "mountpoints": ["/run/archiso/bootmnt"]}]},
    ]})

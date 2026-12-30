"""диски и план разметки. здесь ничего не пишется на диск: только чтение lsblk и расчёты.

план — это отредактированная копия диска. команды получаются из разницы с тем, что
на диске сейчас, поэтому отменить изменения значит просто взять диск заново.
"""
import copy
import json
import os
import re
import subprocess

MiB = 1024 ** 2
GiB = 1024 ** 3
MBR_LIMIT = 2048 * GiB            # дальше MBR адресовать не умеет
MIN_ROOT = 15 * GiB
MIN_ESP = 200 * MiB
ROOMY_ESP = 500 * MiB            # для systemd-boot: ядра и initramfs лежат прямо в EFI
MOUNTS = ("/", "/home", "efi", "swap", "bios")
FORMATS = ("ext4", "btrfs", "fat32", "swap")
TYPE_CODES = {"/": "8300", "/home": "8300", "efi": "ef00", "swap": "8200", "bios": "ef02", None: "8300"}
PT_ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
PT_BIOS = "21686148-6449-6e6f-744e-656564454649"
PT_EXTENDED = ("0x5", "0xf", "0x85")


class Cmd(list):
    """команда; input — что подать ей на вход."""
    def __init__(self, argv, input=None):
        super().__init__(argv)
        self.input = input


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
        raise PlanError("размер пишется так: 512M, 20G или пусто — всё место")
    size = int(float(match.group(1)) * (MiB if match.group(2) in ("M", "М") else GiB))
    size -= size % MiB
    if size < MiB:
        raise PlanError("слишком маленький раздел")
    # «всё место» часто набирают округлённым числом
    if size > limit + GiB // 10:
        raise PlanError("свободно только " + human(limit))
    return min(size, limit)


def mounted(node):
    """смонтировано ли что-нибудь на устройстве или поверх него (LUKS, LVM, Ventoy)."""
    return any(node.get("mountpoints") or []) or any(mounted(child) for child in node.get("children") or [])


def parse_lsblk(data):
    disks = []
    if any(node.get("type") == "part" for node in data["blockdevices"]):
        # без вложенности разделы потерялись бы, и диск выглядел бы пустым
        raise PlanError("lsblk отдал разделы отдельно от дисков")
    for node in data["blockdevices"]:
        if node.get("type") != "disk" or node.get("ro") or not node.get("size"):
            continue
        if re.match(r"/dev/(loop|ram|zram|fd|sr)", node["path"]):
            continue
        children = node.get("children") or []
        busy = mounted(node)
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
                "bios": (child.get("parttype") or "").lower() == PT_BIOS,
                "extended": (child.get("parttype") or "").lower() in PT_EXTENDED,
                "new": False, "format": None, "mount": None,
            })
        disk["parts"].sort(key=lambda part: part["start"])
        disks.append(disk)
    return disks


def verify(disks, sysfs="/sys/class/block"):
    """сверяет разделы с тем, что видит ядро. при расхождении трогать диски нельзя."""
    for disk in disks:
        folder = os.path.join(sysfs, os.path.basename(disk["path"]))
        kernel = {name for name in os.listdir(folder) if os.path.exists(os.path.join(folder, name, "partition"))}
        seen = {os.path.basename(part["path"]) for part in disk["parts"]}
        if kernel != seen:
            raise PlanError("на %s ядро видит разделы: %s, а установщик: %s. перезагрузитесь и сообщите об ошибке"
                            % (disk["path"], ", ".join(sorted(kernel)) or "нет", ", ".join(sorted(seen)) or "нет"))


def scan():
    # NAME обязателен: без него lsblk не вкладывает разделы в диски (children)
    columns = "NAME,PATH,TYPE,SIZE,FSTYPE,LABEL,MOUNTPOINTS,PTTYPE,PARTTYPE,START,LOG-SEC,RM,RO,MODEL"
    result = subprocess.run(["lsblk", "--json", "--tree", "--bytes", "--output", columns],
                            capture_output=True, text=True, check=True)
    disks = parse_lsblk(json.loads(result.stdout))
    verify(disks)
    return disks


def editable(disk, bios=False):
    """None, если диск можно менять, иначе причина. MBR годится только для BIOS."""
    if disk["busy"]:
        return "занят системой (смонтирован)"
    if disk["wipe"] or disk["table"] == "gpt" or (bios and disk["table"] == "dos"):
        return None
    return "нужна новая таблица разделов" if disk["table"] in (None, "dos") else "таблица %s" % disk["table"]


def extended(disk):
    return any(part.get("extended") for part in disk["parts"])


def logical(disk, part):
    return disk["table"] == "dos" and part["num"] > 4


def free_regions(disk):
    """[(начало, размер)] — куда можно поставить раздел, по границам 1 миБ."""
    end = (disk["size"] - MiB) // MiB * MiB      # в конце диска лежит копия GPT
    if disk["table"] == "dos":
        # создаём только основные разделы, их в MBR четыре
        if extended(disk) or len(disk["parts"]) >= 4:
            return []
        end = min(end, MBR_LIMIT)
    cursor, regions = MiB, []
    for part in sorted(disk["parts"], key=lambda item: item["start"]) + [{"start": end, "size": 0}]:
        start = -(-cursor // MiB) * MiB
        stop = min(part["start"], end) // MiB * MiB
        if stop - start >= MiB:
            regions.append((start, stop - start))
        cursor = max(cursor, part["start"] + part["size"])
    return regions


def new_table(disk, table="gpt"):
    disk.update(wipe=True, parts=[], table=table)


def create(disk, start, size):
    used = {part["num"] for part in disk["parts"]}
    num = next(n for n in range(1, 129) if n not in used)
    if disk["table"] == "dos" and num > 4:
        raise PlanError("в MBR не больше четырёх разделов")
    joint = "p" if disk["path"][-1].isdigit() else ""
    part = {"num": num, "path": "%s%s%d" % (disk["path"], joint, num), "start": start, "size": size,
            "fs": None, "label": "", "esp": False, "bios": False, "extended": False,
            "new": True, "format": None, "mount": None}
    disk["parts"].append(part)
    disk["parts"].sort(key=lambda item: item["start"])
    return part


def max_size(disk, part):
    """насколько раздел можно растянуть: до следующего раздела или конца диска."""
    end = (disk["size"] - MiB) // MiB * MiB
    after = [p["start"] for p in disk["parts"] if p["start"] > part["start"]]
    return (min(after + [end]) - part["start"]) // MiB * MiB


def resize(disk, part, size):
    if not part["new"]:
        raise PlanError("размер существующего раздела не меняется: на нём данные")
    part["size"] = min(size, max_size(disk, part))


def delete(disk, part):
    disk["parts"].remove(part)


def fs_after(part):
    return part["format"] or part["fs"]


def set_format(part, fs):
    part["format"] = fs
    if fs is None and part["mount"] == "/":
        part["mount"] = None


def assign(disks, part, mount):
    """назначает точку монтирования; у других разделов такую же снимает."""
    if mount is not None:
        for disk in disks:
            for other in disk["parts"]:
                if other is not part and other["mount"] == mount:
                    other["mount"] = None
    part["mount"] = mount
    if mount == "bios":
        part["format"] = None                    # в нём лежит сырой код GRUB, без файловой системы
    fs = fs_after(part)
    if mount == "/" and part["format"] not in ("ext4", "btrfs"):
        part["format"] = "btrfs"                 # корень всегда форматируется; ext4 можно выбрать самому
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


def root_disk(disks):
    return next((disk for disk in disks if any(p["mount"] == "/" for p in disk["parts"])), None)


def has_bios_boot(disk):
    return any(p["mount"] == "bios" or p.get("bios") for p in disk["parts"])


def problems(disks, loader, bios=False):
    """что мешает поставить систему по этому плану. bios — компьютер загружен без UEFI."""
    parts = [part for disk in disks for part in disk["parts"]]
    by_mount = {part["mount"]: part for part in parts if part["mount"]}
    found = []
    root, efi = by_mount.get("/"), by_mount.get("efi")
    if not root:
        found.append("не назначен раздел для /")
    elif not root["format"]:
        found.append("раздел для / нужно отформатировать")
    elif root["size"] < MIN_ROOT:
        found.append("для / нужно не меньше " + human(MIN_ROOT))
    if bios:
        disk = root_disk(disks)
        if disk and disk["table"] == "gpt" and not has_bios_boot(disk):
            found.append("на %s нужен раздел BIOS boot (1 МБ)" % disk["path"])
        if loader != "grub":
            found.append("в режиме BIOS работает только GRUB")
        return found
    if not efi:
        found.append("не назначен EFI-раздел")
    else:
        if efi["size"] < MIN_ESP:
            found.append("EFI-раздел меньше " + human(MIN_ESP))
        if fs_after(efi) not in ("vfat", "fat32"):
            found.append("EFI-раздел должен быть в FAT32")
        if not efi["new"] and not efi["esp"]:
            found.append("%s не помечен как EFI: создайте раздел заново" % efi["path"])
    if loader not in ("grub", "systemd-boot"):
        found.append("не выбран загрузчик")
    return found


def warnings(disks, before, loader=None):
    """что будет потеряно и что может пойти не так."""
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


def subvolumes(disks, mounts):
    """подтома для отката: {имя: куда монтировать}. отдельный /home остаётся своим разделом."""
    found = {"@": "/", "@home": "/home", "@log": "/var/log", "@pkg": "/var/cache/pacman/pkg",
             "@images": "/var/lib/libvirt/images", "@snapshots": "/.snapshots"}
    if "/home" in mounts:
        del found["@home"]
    return found


def commands(disks, before, loader, rollback=False):
    """команды разметки, форматирования и монтирования в порядке выполнения."""
    table, fill, mounts = [], [], {}
    for disk, old in zip(disks, before):
        if not changed(disk, old) and not any(p["mount"] for p in disk["parts"]):
            continue
        sector, path, mbr = disk["sector"], disk["path"], disk["table"] == "dos"
        if disk["wipe"]:
            table.append(Cmd(["sgdisk", "--zap-all", path]))
            table.append(Cmd(["sfdisk", "--wipe", "always", path], "label: dos\n") if mbr else Cmd(["sgdisk", "--clear", path]))
        else:
            kept = {part["num"] for part in disk["parts"] if not part["new"]}
            table += [Cmd(["sfdisk", "--delete", path, str(n)] if mbr else ["sgdisk", "-d", str(n), path])
                      for n in originals(disk, old) if n not in kept]
        for part in disk["parts"]:
            if part["new"]:
                first = part["start"] // sector
                last = (part["start"] + part["size"]) // sector - 1
                if mbr:
                    line = "start=%d, size=%d, type=%s\n" % (
                        first, last - first + 1, "82" if part["mount"] == "swap" else "83")
                    table.append(Cmd(["sfdisk", "-N", str(part["num"]), path], line))
                else:
                    table.append(Cmd(["sgdisk", "-n", "%d:%d:%d" % (part["num"], first, last),
                                      "-t", "%d:%s" % (part["num"], TYPE_CODES[part["mount"]]), path]))
        if mbr and disk["wipe"]:
            # некоторые BIOS грузятся только с диска, где есть активный раздел
            table += [Cmd(["sfdisk", "--activate", path, str(p["num"])]) for p in disk["parts"] if p["mount"] == "/"]
        if changed(disk, old):
            table.append(Cmd(["partprobe", path]))
        for part in disk["parts"]:
            mkfs = {"ext4": ["mkfs.ext4", "-F"], "btrfs": ["mkfs.btrfs", "-f"],
                    "fat32": ["mkfs.fat", "-F", "32"], "swap": ["mkswap"]}
            if part["format"]:
                fill.append(Cmd(mkfs[part["format"]] + [part["path"]]))
            elif part["mount"] == "bios" and part["new"]:
                fill.append(Cmd(["wipefs", "-a", part["path"]]))
            if part["mount"]:
                mounts[part["mount"]] = part["path"]
    # systemd-boot читает ядра только из самого EFI-раздела
    efi_point = "/boot" if loader == "systemd-boot" else "/boot/efi"
    # после mkfs ждём udev, а тип называем сами: mount не должен угадывать по старой метке
    result = table + ([Cmd(["udevadm", "settle"])] if table else []) + fill
    if fill:
        result.append(Cmd(["udevadm", "settle"]))
    kind = next((["-t", part["format"]] for disk in disks for part in disk["parts"]
                 if part["mount"] == "/" and part["format"]), [])
    if "/" in mounts and rollback:
        layout = subvolumes(disks, mounts)
        result.append(Cmd(["mount", *kind, mounts["/"], "/mnt"]))
        result += [Cmd(["btrfs", "subvolume", "create", "/mnt/" + name]) for name in layout]
        # образы виртуалок без копирования при записи, иначе они сильно фрагментируются
        result.append(Cmd(["chattr", "+C", "/mnt/@images"]))
        result.append(Cmd(["umount", "/mnt"]))
        for name, point in layout.items():
            options = "subvol=%s,compress=zstd:1" % name
            result.append(Cmd(["mount", "--mkdir", *kind, "-o", options, mounts["/"], ("/mnt" + point).rstrip("/")]))
    elif "/" in mounts:
        result.append(Cmd(["mount", *kind, mounts["/"], "/mnt"]))
    for key, point in (("/home", "/home"), ("efi", efi_point)):
        if key in mounts:
            result.append(Cmd(["mount", "--mkdir", mounts[key], "/mnt" + point]))
    if "swap" in mounts:
        result.append(Cmd(["swapon", mounts["swap"]]))
    return result


def suggest(disks, bios=False):
    """авторазметка: копия плана, в которой добавлено недостающее.

    ничего не удаляет и не форматирует из того, что уже есть на дисках. использует только
    свободное место и совсем пустые диски, флешки не трогает.
    """
    plan = snapshot(disks)
    usable = [disk for disk in plan if not disk["busy"] and not disk["removable"]]
    mounted = {part["mount"] for disk in plan for part in disk["parts"] if part["mount"]}
    if not bios and {"/", "efi"} <= mounted:
        raise PlanError("корень и EFI уже назначены")

    if not bios and "efi" not in mounted:
        ready = [part for disk in usable for part in disk["parts"]
                 if part["esp"] and fs_after(part) == "vfat" and part["size"] >= MIN_ESP]
        if ready:
            assign(plan, max(ready, key=lambda part: part["size"]), "efi")
            mounted.add("efi")

    spaces = []
    for disk in usable:
        blank = not disk["parts"] and disk["table"] is None and not disk["wipe"]
        if blank:
            new_table(disk, "dos" if bios and disk["size"] <= MBR_LIMIT else "gpt")
        if editable(disk, bios) is None:
            spaces += [(size, disk, start) for start, size in free_regions(disk)]
    used = []

    def take(disk, start, size, mount):
        assign(plan, create(disk, start, size), mount)
        used.append(disk["path"])
        return start + size

    def needs_boot(disk):
        return bios and disk["table"] == "gpt" and not has_bios_boot(disk)

    if "/" in mounted:
        if bios:
            target = root_disk(plan)
            if not needs_boot(target):
                raise PlanError("всё нужное уже назначено")
            gaps = [(start, size) for size, disk, start in spaces if disk is target]
            if not gaps:
                raise PlanError("на диске с корнем нет свободного мегабайта для BIOS boot")
            take(target, gaps[0][0], MiB, "bios")
        else:
            size, disk, start = max(spaces, key=lambda space: space[0], default=(0, None, 0))
            if size < GiB:
                raise PlanError("свободного места для EFI не хватает")
            take(disk, start, GiB, "efi")
    else:
        esp = 0 if bios or "efi" in mounted else GiB
        need = esp + MIN_ROOT
        if not spaces or max(size for size, _, _ in spaces) < need:
            raise PlanError("свободного места не хватает: нужно %s одним куском. удалите ненужный раздел "
                            "или освободите место в другой системе." % human(need))
        size, disk, start = max(spaces, key=lambda space: space[0])
        stop = start + size
        if needs_boot(disk):
            start = take(disk, start, MiB, "bios")
        if esp:
            start = take(disk, start, esp, "efi")
        swap = 4 * GiB if "swap" not in mounted and stop - start >= 40 * GiB else 0
        if disk["table"] == "dos" and len(disk["parts"]) > 2:
            swap = 0                                    # в MBR остался один свободный номер
        start = take(disk, start, stop - start - swap, "/")
        if swap:
            take(disk, start, swap, "swap")
    # диску, на который ничего не легло, новая таблица не нужна
    for number, disk in enumerate(plan):
        if disk["wipe"] and not disks[number]["wipe"] and disk["path"] not in used:
            plan[number] = snapshot(disks[number])
    return plan


def snapshot(disks):
    return copy.deepcopy(disks)


def choices(disks, bios=False):
    """готовые варианты для простой установки: [(вид, диск, план)].

    "empty" — пустой диск целиком, "free" — только свободное место рядом с тем, что есть,
    "wipe" — стереть занятый диск. каждый вариант целиком помещается на своём диске;
    сначала идут те, что ничего не удаляют.
    """
    safe, wipe = [], []
    for number, disk in enumerate(disks):
        if disk["busy"] or disk["removable"]:
            continue
        kinds = ["free" if disk["parts"] else "empty"] + (["wipe"] if disk["parts"] else [])
        for kind in kinds:
            alone = snapshot(disk)
            if kind == "wipe":
                new_table(alone, "dos" if bios and disk["size"] <= MBR_LIMIT else "gpt")
            try:
                done = suggest([alone], bios)[0]
            except PlanError:
                continue
            plan = snapshot(disks)
            plan[number] = done
            (wipe if kind == "wipe" else safe).append((kind, done, plan))
    safe.sort(key=lambda option: -sum(p["size"] for p in option[1]["parts"] if p["new"]))
    return safe + wipe


def pick_loader(disks, bios=False):
    """GRUB на BIOS и когда на дисках остаётся другая система, иначе systemd-boot."""
    if bios:
        return "grub"
    for disk in disks:
        if disk["busy"] or disk["removable"]:
            continue
        for part in disk["parts"]:
            kept = not part["new"] and not part["format"]
            if kept and (part["mount"] == "efi" or part["fs"] in ("ntfs", "BitLocker", "ext4", "btrfs", "xfs")):
                return "grub"
    return "systemd-boot"


def demo():
    """выдуманные диски: один с Windows, один пустой и сама флешка."""
    def part(num, start, size, fs, label="", esp=False):
        return {"type": "part", "path": "/dev/nvme0n1p%d" % num, "start": start // 512, "size": size,
                "fstype": fs, "label": label, "parttype": PT_ESP if esp else None}
    return parse_lsblk({"blockdevices": [
        {"type": "disk", "path": "/dev/nvme0n1", "size": 476 * GiB, "pttype": "gpt", "model": "Demo SSD",
         "children": [part(1, MiB, 260 * MiB, "vfat", "SYSTEM", True),
                      part(2, 261 * MiB, 200 * GiB, "ntfs", "Windows")]},
        {"type": "disk", "path": "/dev/sda", "size": 120 * GiB, "pttype": None, "model": "пустой диск"},
        {"type": "disk", "path": "/dev/sdb", "size": 16 * GiB, "pttype": "dos", "rm": True, "model": "флешка",
         "children": [{"type": "part", "path": "/dev/sdb1", "start": 2048, "size": 15 * GiB,
                       "fstype": "iso9660", "mountpoints": ["/run/archiso/bootmnt"]}]},
    ]})

#!/bin/bash
# Оформление Arven в установленной системе:  arven-setup.sh /mnt
set -euo pipefail
root="${1:?укажите корень новой системы, например /mnt}"
[ -f "$root/usr/lib/os-release" ] || { echo "в $root нет системы"; exit 1; }
fetch="$root/etc/skel/.config/fastfetch"
mkdir -p "$root/usr/local/bin" "$root/etc/pacman.d/hooks" "$fetch"

# 1. имя и версия системы
cat > "$root/usr/local/bin/arven-branding" <<'END'
#!/bin/sh
version=02
f="${1:-}/usr/lib/os-release"
sed -i -E '/^(NAME|PRETTY_NAME|VERSION|VERSION_ID|ANSI_COLOR)=/d' "$f"
cat >> "$f" <<EOF
NAME="Arven Linux"
PRETTY_NAME="Arven Linux $version"
VERSION="$version"
VERSION_ID="$version"
ANSI_COLOR="0;37"
EOF
END
chmod 755 "$root/usr/local/bin/arven-branding"

# 2. повторять после обновлений
cat > "$root/etc/pacman.d/hooks/arven.hook" <<'END'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = filesystem

[Action]
When = PostTransaction
Exec = /usr/local/bin/arven-branding
END

# 3. fastfetch для новых пользователей
cat > "$fetch/arven.txt" <<'END'
      .;;.
    .;;'';;.
  .;;'    ';;.
.;;'  .;;.  ';;.
''  .;;'';;.  ''
    ''    ''

   a r v e n
END
cat > "$fetch/config.jsonc" <<'END'
{
  "logo": { "type": "file", "source": "~/.config/fastfetch/arven.txt",
            "color": { "1": "white" }, "padding": { "left": 1, "right": 3 } },
  "display": { "separator": "", "color": { "keys": "light_black", "title": "white" } },
  "modules": [
    "break",
    { "type": "title", "format": "{user-name}" },
    "break",
    { "type": "os",       "key": "\uf17c  os",        "keyWidth": 10, "format": "{pretty-name} {arch}" },
    { "type": "packages", "key": "\udb80\udfd6  pkg", "keyWidth": 10 },
    { "type": "memory",   "key": "\udb81\ude1a  ram", "keyWidth": 10 },
    { "type": "shell",    "key": "\uf489  sh",        "keyWidth": 10, "format": "{pretty-name} {version}" },
    "break",
    { "type": "colors", "symbol": "circle" }
  ]
}
END

"$root/usr/local/bin/arven-branding" "$root"
echo "оформление Arven установлено в $root"

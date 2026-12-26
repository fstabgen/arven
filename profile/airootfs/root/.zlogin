# fix for screen readers
if grep -Fqa 'accessibility=' /proc/cmdline &> /dev/null; then
    setopt SINGLE_LINE_ZLE
fi

~/.automated_script.sh
[[ $(tty) == /dev/tty1 ]] && python3 /usr/local/bin/get.py

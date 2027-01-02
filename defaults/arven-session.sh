#!/bin/sh
# /usr/local/bin/arven-session: запуск Arven того пользователя, который вошёл.
exec "${XDG_DATA_HOME:-$HOME/.local/share}/arven/bin/arven-session" "$@"

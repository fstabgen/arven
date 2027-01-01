#!/bin/bash
set -e

sudo pacman -S --needed git-filter-repo

git filter-repo --force --message-callback '
import re
return re.sub(rb"https?://\S*claude\S*", b"", message, flags=re.I)
'

git push --force --all
git push --force --tags


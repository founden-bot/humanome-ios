#!/bin/sh
# Sends the app's sources and its generated body to the build repository, whose Mac runners build and test it.
# The geometry lives there and not in the site's repository, which is close to its size limit.
set -e
cd "$(dirname "$0")/.."
REPO="${TMPDIR:-/tmp}/humanome-ios"
URL="$FOUNDEN_BACKEND_URL/enterprise/companies/$FOUNDEN_COMPANY_ID/github/git/founden-bot/humanome-ios.git"
mkdir -p "$REPO"
[ -d "$REPO/.git" ] || git -C "$REPO" init -q -b main
rsync -a --delete --exclude .git --exclude build --exclude "*.xcodeproj" --exclude .DS_Store --exclude .gitignore --exclude i18n --exclude store ./ "$REPO/"
printf 'build/\n*.xcodeproj\n.DS_Store\n' > "$REPO/.gitignore"
cd "$REPO"
git add -A
git -c user.name="founden-bot" -c user.email="founden-bot@users.noreply.github.com" commit -qm "${1:-Update the app}

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" || true
git -c http.postBuffer=157286400 -c http.extraHeader="Authorization: Bearer $FOUNDEN_API_TOKEN" push -qf "$URL" main
git log --oneline | head -3

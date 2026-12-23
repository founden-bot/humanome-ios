#!/bin/sh
# Pushes /tmp/out to the branch results-<lane>. $1 says how far the build is: "part" or "done".
cd /tmp/out && rm -rf .git && git init -q -b results && git config user.name build && git config user.email build@users.noreply.github.com
echo "$HEAD_SHA $1" > commit.txt
git add -A && git commit -qm "Results of $HEAD_SHA ($1)" && git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" "results:results-$LANE" > /dev/null 2>&1
rm -rf .git

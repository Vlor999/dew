#!/bin/zsh
# Kills ONLY Dew dev builds (anything running from a build/DerivedData or worktree build dir).
# Never touches /Applications/Dew.app (the user's installed browser).
pids=($(ps -axo pid=,command= | awk '/\/build\/DerivedData\/.*Dew\.app\/Contents\// && !/awk/ {print $1}'))
if (( ${#pids} )); then kill ${pids} 2>/dev/null; sleep 0.5; kill -9 ${pids} 2>/dev/null; fi
echo "killed ${#pids} dev process(es)"

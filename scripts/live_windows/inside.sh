#!/bin/sh
# The same as inside.cmd, for Git Bash: inside.sh NAME FOLDER DEITTY
name=$1 folder=$2 deitty=$3
env | grep -E '^(TERM|TERM_PROGRAM|TERM_PROGRAM_VERSION|COLORTERM|MSYS|MSYSTEM)=' | sort > "$folder/$name.around.txt"
"$deitty" --json > "$folder/$name.json" 2> "$folder/$name.errors.txt"
"$deitty" > "$folder/$name.txt" 2>> "$folder/$name.errors.txt"
touch "$folder/$name.done"

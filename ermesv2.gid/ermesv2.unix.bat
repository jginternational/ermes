#!/bin/bash

# ProblemName     = $1
# ProblemPath     = $2
# ProblemTypePath = $3

# OutputFile: $2/$1.info

ERMES_EXE="$3/exec/unix/ERMES_20.0.6"

rm -f "$2/$1.info" 
rm -f "$2/$1.flavia.res" 
rm -f "$2/$1.post.res"
rm -f "$2/$1.post.msh"

# the executable can lose its permission when it is copied or unzipped
[ -x "$ERMES_EXE" ] || chmod +x "$ERMES_EXE" 2>/dev/null

# ERMES reads and writes its files in the working directory
cd "$2" || exit 1

"$ERMES_EXE" "$1" > "$2/$1.info" 2>&1

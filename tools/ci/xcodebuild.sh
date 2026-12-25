#!/bin/bash
# xcodebuild with only the lines that matter. Compile errors also show up on the GitHub commit, at their line.
set -uo pipefail
mkdir -p build
xcodebuild "$@" > build/xcodebuild.log 2>&1
code=$?
grep -E '(error|warning): .*|\*\* .* \*\*' build/xcodebuild.log | grep -vE 'SourcePackages|DerivedData|build/sim/' | sort -u | head -60
if [ $code -ne 0 ]; then
  here="$(pwd)/"
  grep -E 'error:' build/xcodebuild.log | sort -u | head -10 | while IFS= read -r l; do
    l="${l#"$here"}"
    if [[ "$l" =~ ^([^:]+):([0-9]+):[0-9]+:\ (fatal\ )?error:\ (.*)$ ]]; then echo "::error file=${BASH_REMATCH[1]},line=${BASH_REMATCH[2]}::${BASH_REMATCH[4]}"
    else echo "::error::$l"; fi
  done
  tail -40 build/xcodebuild.log
fi
exit $code

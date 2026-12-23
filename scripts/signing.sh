#!/bin/bash
# Prints what to sign a local build with: the first Apple Development certificate in this Mac's Keychain,
# or "-" (ad hoc) when there is none. Looked up on every run, so no name or email is written in the repo.
id=$(security find-identity -v -p codesigning 2>/dev/null | awk '/"Apple Development: / { print $2; exit }')
echo "${id:--}"

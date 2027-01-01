#!/bin/sh
# DBS Connect Release Manager — double-click on macOS (or: ./release.command)
cd "$(dirname "$0")"
node dbs/scripts/release.js

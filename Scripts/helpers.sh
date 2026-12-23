#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p .build/Helpers
swiftc Sources/Launcher/main.swift -o .build/Helpers/Launcher

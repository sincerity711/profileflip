#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
Scripts/helpers.sh
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -D CHECKS Sources/Manager/{Models,Google,Douyin,WebsiteAccounts,Manager,Artwork,Browser,Inheritance}.swift Tests/{Smoke,GoogleTests,EdgeAndDouyinTests}.swift -o .build/smoke
.build/smoke "$@"

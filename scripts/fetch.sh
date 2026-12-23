#!/bin/bash
# fetch.sh <folder> official|patched
# Gets the official sources that SideStore 0.7.0-alpha was built from into <folder>/em_proxy and
# <folder>/SideStore. "patched" also applies patches/ to them.
set -euo pipefail

SIDESTORE=6032424a0e56c1c319762e786099bdd9186a238b  # tag 0.7.0-alpha; fixes the submodules too
EM_PROXY=6e117e140ca7cff4ff106bdefa18147552a0e592   # tag v0.9.3, the version that minimuxer uses

patches=$(cd "$(dirname "$0")/../patches" && pwd)
mkdir -p "$1"
folder=$(cd "$1" && pwd)

get() {
  git init -q "$folder/$1"
  git -C "$folder/$1" fetch -q --depth 1 "https://github.com/SideStore/$1" "$2"
  git -C "$folder/$1" checkout -q --detach FETCH_HEAD
}

get em_proxy $EM_PROXY
get SideStore $SIDESTORE
git -C "$folder/SideStore" submodule --quiet update --init --recursive --depth 1

case $2 in
  official) ;;
  patched)
    git -C "$folder/em_proxy" apply "$patches/em_proxy.patch"
    git -C "$folder/SideStore/Dependencies/minimuxer" apply "$patches/minimuxer.patch"
    git -C "$folder/SideStore" apply "$patches/SideStore.patch"
    ;;
  *) echo "official or patched?" >&2; exit 2 ;;
esac

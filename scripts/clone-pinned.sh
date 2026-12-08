#!/bin/sh
set -eu
repo=$1
rev=$2
dest=$3
tag=${4:-}
rm -rf "$dest"
mkdir -p "$dest"
git -C "$dest" init -q
git -C "$dest" remote add origin "$repo"
git -C "$dest" fetch -q --depth 1 origin "$rev"
git -C "$dest" checkout -q FETCH_HEAD
if [ -n "$tag" ]; then
  git -C "$dest" fetch -q --depth 1 origin "refs/tags/$tag:refs/tags/$tag"
fi

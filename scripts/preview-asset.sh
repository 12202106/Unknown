#!/bin/bash
set -eu -o pipefail
cd "$(dirname "$0")/.."
{
 echo '#if !os(iOS)'
 printf 'enum Sample {static let str="'
 magick Luma/Assets.xcassets/Summit.imageset/Summit.png -resize '128x160!' -depth 8 rgba:- |base64 |tr -d '\n'
 printf '"}\n#endif\n'
} > Luma/Swift/PreviewPixels.swift

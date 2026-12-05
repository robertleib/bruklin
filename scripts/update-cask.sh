#!/bin/bash
# After a release build, point the Homebrew cask at the new version.
#   ./scripts/update-cask.sh 1.0.0
# Then copy Casks/bruklin.rb into the robertleib/homebrew-tap repo and push it.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?usage: update-cask.sh VERSION}"
SHA="$(shasum -a 256 build/bruklin.zip | cut -d' ' -f1)"
sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" Casks/bruklin.rb
echo "Casks/bruklin.rb -> v$VERSION ($SHA)"

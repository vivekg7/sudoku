#!/usr/bin/env bash
# Release helper for the Sudoku app and CLI.
#
#   scripts/release.sh bump 1.7.0   # set every version field, build number +1
#   scripts/release.sh build        # check everything, build signed artifacts
#   scripts/release.sh publish      # tag, push the tag, create the GitHub release
#
# `build` writes to local/releases/v<version>/ (git-ignored):
#   sudoku_v<version>+<build>.aab        for Play Console (upload by hand)
#   sudoku_v<version>-<abi>-release.apk  per-ABI APKs for the GitHub release
#   sudoku_v<version>_macos.zip          universal macOS app
#   SHA256SUMS
# CLI binaries for Linux/macOS/Windows are built and attached to the GitHub
# release by .github/workflows/release-cli.yml once `publish` creates it.
#
# Release notes come from the "## v<version>" section of CHANGELOG.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/apps/flutter_app"
APP_PUBSPEC="$APP/pubspec.yaml"

die() { echo "release: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

# "1.7.0+10" from the app pubspec.
full_version() { sed -n 's/^version:[[:space:]]*\([0-9.]*+[0-9]*\).*/\1/p' "$APP_PUBSPEC"; }
version_name() { full_version | cut -d+ -f1; }
build_number() { full_version | cut -d+ -f2; }

# The CHANGELOG section for version $1, without its heading.
release_notes() {
  awk -v v="## v$1" '
    index($0, v) == 1 { on = 1; next }
    on && (/^## / || /^---+ *$/) { exit }
    on && NF == 0 { blanks++; next }
    on { if (seen) while (blanks-- > 0) print ""; blanks = 0; seen = 1; print }
  ' "$ROOT/CHANGELOG.md"
}

cmd_bump() {
  local new="${1:-}"
  [[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: release.sh bump X.Y.Z"
  local code=$(($(build_number) + 1))
  perl -pi -e "s/^version:.*/version: $new+$code/" "$APP_PUBSPEC"
  for p in packages/sudoku_core packages/sudoku_pdf apps/cli; do
    perl -pi -e "s/^version:.*/version: $new/" "$ROOT/$p/pubspec.yaml"
  done
  perl -pi -e "s/^const appVersion = .*/const appVersion = '$new';/" "$APP/lib/app_version.dart"
  perl -pi -e "s/^const cliVersion = .*/const cliVersion = '$new';/" "$ROOT/apps/cli/lib/src/version.dart"
  (cd "$ROOT" && flutter pub get >/dev/null)
  echo "Bumped to $new+$code. Add a '## v$new' section to CHANGELOG.md, then commit."
}

check_tree() {
  local v; v="$(version_name)"
  [[ -z "$(git -C "$ROOT" status --porcelain)" ]] || die "working tree is not clean"
  [[ -n "$(release_notes "$v")" ]] || die "CHANGELOG.md has no '## v$v' section"
  [[ -f "$APP/android/key.properties" ]] ||
    die "android/key.properties is missing: restore the upload key from the vault (see README)"
}

run_checks() {
  step "Format, analyze and test"
  (cd "$ROOT" && flutter pub get >/dev/null)
  (cd "$ROOT" && dart format --output=none --set-exit-if-changed \
    packages apps/cli apps/flutter_app/lib apps/flutter_app/test >/dev/null) ||
    die "dart format would change files"
  for p in packages/sudoku_core packages/sudoku_pdf apps/cli; do
    (cd "$ROOT/$p" && dart analyze --fatal-infos && dart test)
  done
  (cd "$APP" && flutter analyze && flutter test)
}

cmd_build() {
  check_tree
  local v b out
  v="$(version_name)"; b="$(build_number)"
  out="$ROOT/local/releases/v$v"
  run_checks
  mkdir -p "$out"

  step "Android App Bundle (Play)"
  (cd "$APP" && flutter build appbundle --release)
  cp "$APP/build/app/outputs/bundle/release/app-release.aab" "$out/sudoku_v$v+$b.aab"

  step "Per-ABI APKs (GitHub)"
  (cd "$APP" && flutter build apk --release --split-per-abi)
  for abi in arm64-v8a armeabi-v7a x86_64; do
    cp "$APP/build/app/outputs/flutter-apk/app-$abi-release.apk" \
      "$out/sudoku_v$v-$abi-release.apk"
  done

  step "Check the upload signature"
  local expected="CA:61:9C:E1:17:88:10:74:41:BF:4A:1A:38:FA:54:20:30:A3:8F:01"
  keytool -printcert -jarfile "$out/sudoku_v$v+$b.aab" | grep -q "SHA1: $expected" ||
    die "the AAB is not signed with the Play upload key ($expected)"

  if [[ "$(uname)" == Darwin ]]; then
    step "macOS app"
    (cd "$APP" && flutter build macos --release)
    (cd "$APP/build/macos/Build/Products/Release" &&
      ditto -c -k --keepParent sudoku.app "$out/sudoku_v${v}_macos.zip")
  fi

  step "Checksums"
  (cd "$out" && shasum -a 256 ./*.apk ./*.zip 2>/dev/null >SHA256SUMS || true)
  ls -lh "$out"
  echo
  echo "Built v$v+$b. Upload the .aab to Play Console, then run: scripts/release.sh publish"
}

cmd_publish() {
  local v b out tag
  v="$(version_name)"; b="$(build_number)"; tag="v$v"
  out="$ROOT/local/releases/$tag"
  [[ -z "$(git -C "$ROOT" status --porcelain)" ]] || die "working tree is not clean"
  ls "$out"/*.apk >/dev/null 2>&1 || die "no build in $out: run scripts/release.sh build"
  [[ "$(git -C "$ROOT" rev-parse --abbrev-ref HEAD)" == main ]] || die "not on main"

  step "Tag $tag and push"
  git -C "$ROOT" tag -a "$tag" -m "$tag"
  git -C "$ROOT" push origin main "$tag"

  step "GitHub release $tag"
  release_notes "$v" >"$out/NOTES.md"
  local assets=("$out"/*.apk "$out/SHA256SUMS")
  [[ -f "$out/sudoku_v${v}_macos.zip" ]] && assets+=("$out/sudoku_v${v}_macos.zip")
  gh release create "$tag" --title "$tag" --notes-file "$out/NOTES.md" "${assets[@]}"
  echo "CLI binaries are attached by the release-cli workflow in a few minutes."
}

case "${1:-}" in
  bump) shift; cmd_bump "$@" ;;
  build) cmd_build ;;
  publish) cmd_publish ;;
  notes) release_notes "$(version_name)" ;;
  *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac

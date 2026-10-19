#!/bin/zsh
# What CI runs (.github/workflows/ci.yml), run on this Mac before pushing:
#
#   C engine   make ci, make demo and the trace fixtures with clang and gcc,
#              on macOS and on Linux (Docker), plus the sanitizers on Linux
#   Swift      swift build and swift test, failing on any expression that takes
#              over 200 ms to type-check: CI's Xcode is older than this Mac's
#              and gives up on those (2acfdc0 passed here and failed there),
#              then make app
#
#   scripts/check.sh            the working tree as it is, committed or not
#   scripts/check.sh <commit>   one commit (the pre-push hook passes what's pushed)
#   make check                  the same as the first
#
# Never runs in the repo itself: `make ci` starts with `make clean`, which
# deletes build/ (the app you're running, the notarized release). It works on
# copies under .build/check, kept between runs so builds stay incremental.
# Without Docker running, the Linux jobs are skipped with a note.
set -euo pipefail

repo=${0:A:h:h}
cd $repo
work=$repo/.build/check
src=$work/src   # the code being checked, exactly; nothing is built in it
mac=$work/mac   # where this Mac's jobs build
log=$work/last.log
mkdir -p $work $mac

# Every step's output goes to $log; only a failure shows it, errors first.
run() {
  local name=$1
  shift
  printf '  %-36s' "$name"
  if "$@" >$log 2>&1; then
    print ok
  else
    print FAILED
    local errors=$(grep -E "error:|took [0-9]+ms to type-check|FAIL|stale|explicit types" $log | sort -u | head -20)
    local shown=${errors:-$(tail -40 $log)}
    # Paths as in the repo, not the copy.
    print -r -- ${shown//$mac\//}
    print "\nfull log: $log"
    exit 1
  fi
}

# The snapshot: one commit, or every tracked and untracked (not ignored) file
# in the working tree as it is now.
rm -rf $src
mkdir -p $src
if (( $# )); then
  git archive "$1" | tar -x -C $src
  print "Checking $(git log -1 --format='%h %s' "$1")"
else
  for f in ${(0)"$(git ls-files -z -co --exclude-standard)"}; do
    [[ -e $f ]] && print -rN -- $f
  done | tar --null -T - -cf - | tar -x -C $src
  print "Checking the working tree"
fi
# Only files whose contents changed are copied (and get a fresh time), so the
# incremental builds in $mac never miss an edit. build/ and .build/ are the
# builds themselves.
rsync -rlpc --delete --exclude=/build/ --exclude=/.build/ $src/ $mac/

c_job() {
  CC=$1 make ci
  make demo
  make traces
  diff -r tests/traces $src/tests/traces || { print "tests/traces is stale: run make traces and commit"; return 1 }
}

# The warning only comes when a file compiles, and an incremental build skips
# a file that hasn't changed: files that were too slow last time are touched
# so they compile (and fail) again until they're fixed.
slow=$work/slow-files
swift_build() {
  [[ -f $slow ]] && { touch -- ${(f)"$(<$slow)"}(N); rm $slow }
  swift build --build-tests -Xswiftc -Xfrontend -Xswiftc -warn-long-expression-type-checking=200 2>&1 \
    | tee $work/swift-build.log
  local lines=$(grep -E "took [0-9]+ms to type-check" $work/swift-build.log | grep -E "^/")
  if [[ -n $lines ]]; then
    print -r -- $lines | cut -d: -f1 | sort -u >$slow
    print "Too slow to type-check for CI's older compiler: give these explicit types."
    return 1
  fi
}

print "\nmacOS"
cd $mac
run "C engine, clang" c_job clang
run "C engine, gcc" c_job gcc
run "Swift build" swift_build
run "Swift tests" swift test -Xswiftc -Xfrontend -Xswiftc -warn-long-expression-type-checking=200
run "make app" make app

print "\nLinux (Docker)"
path+=($HOME/.docker/bin)
[[ -z ${DOCKER_HOST:-} && -S $HOME/.docker/run/docker.sock ]] && export DOCKER_HOST=unix://$HOME/.docker/run/docker.sock
if ! docker info >/dev/null 2>&1; then
  print "  skipped: Docker isn't running (CI still runs these)"
else
  image=macpets-ci-linux
  run "image" docker build -q -t $image -f $src/tools/ci/linux.Dockerfile $src/tools/ci
  # The snapshot goes in read-only and is copied, so nothing built leaks out.
  linux() { docker run --rm -v $src:/src:ro $image sh -c "cp -R /src /work && cd /work && $1" }
  for cc in clang gcc; do
    run "C engine, $cc" linux "CC=$cc make ci && make demo && make traces && diff -r tests/traces /src/tests/traces"
  done
  sanitize='CFLAGS="-O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer"'
  run "sanitizers" linux "make clean && make $sanitize test && make $sanitize demo"
fi

print "\nAll checks passed."

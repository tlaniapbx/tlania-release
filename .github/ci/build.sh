#!/bin/bash
# Builds tlania-release, tlania and tlania-branding in an AlmaLinux 10 container and runs the
# repository tests.
#
#   sudo docker run --rm -v "$PWD":/src -w /src almalinux:10 bash .github/ci/build.sh
#
# Output: $OUT, default ci-out/ (RPMs, SRPM, build log, rpmlint report).
set -uo pipefail
top=$(pwd)
out=${OUT:-$top/ci-out}
mkdir -p "$out"
# RPMs of a previous run would be picked up by the tests and published as artifacts
rm -f "$out"/*.rpm
spec=tlania-release.spec
group() { echo "::group::$*"; }
endgroup() { echo "::endgroup::"; }
die() { echo "::error::$*"; exit 1; }

group "Build dependencies"
dnf -y -q install epel-release || die "epel-release"
dnf -y -q install rpm-build rpmlint gnupg2 cpio || die "tools"
endgroup

group "rpmbuild"
src=$(mktemp -d)
# src/branding/ holds the tlania-branding artwork; rpmbuild looks every source up flat
cp -p $(find src -maxdepth 2 -type f) LICENSE NOTICE "$src/"
if ! rpmbuild -ba --define "_sourcedir $src" "$spec" > "$out/build.log" 2>&1; then
    tail -60 "$out/build.log"; endgroup; die "rpmbuild failed (ci-out/build.log)"
fi
find "$(rpm --eval '%{_rpmdir}')" "$(rpm --eval '%{_srcrpmdir}')" -name 'tlania*.rpm' -exec cp {} "$out/" \;
ls -l "$out"/*.rpm
endgroup

group "Tests"
fail=0
for t in tests/*_test.sh; do
    if bash "$t" "$out"; then echo "PASS $t"; else echo "FAIL $t"; fail=1; fi
done
endgroup

group "rpmlint"
rpmlint "$out"/*.rpm > "$out/rpmlint.txt" 2>&1 || true
cat "$out/rpmlint.txt"
if grep -E ' E: ' "$out/rpmlint.txt"; then die "rpmlint errors"; fi
endgroup
[ $fail = 0 ] || die "tests failed"

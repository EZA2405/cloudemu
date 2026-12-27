set +e +o pipefail
run(){ CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard -run "OnlyGrow|OnlyShrink|OnlyRise" 2>&1 | grep -- '_test.go:[0-9]*:\|--- FAIL' | sed -E 's/\([0-9.]+s\)//; s/^ *[a-z_]+_test.go:[0-9]+: //; s#docs/architecture(-rules)?\.md#DOC#g' | sort > $1; }
run /tmp/head.txt
git worktree add -q /tmp/base 5e499e703
(cd /tmp/base && run /tmp/base.txt)
wc -l /tmp/head.txt /tmp/base.txt
test -s /tmp/base.txt
diff /tmp/base.txt /tmp/head.txt
echo SAME_AS_BASE
CLOUDEMU_RATCHET_BASE=5e499e703 go test -count=1 ./internal/archguard -run "OnlyGrow|OnlyShrink|OnlyRise" 2>&1 | grep -- '_test.go:[0-9]*:\|--- FAIL\|^ok' | cut -c1-300

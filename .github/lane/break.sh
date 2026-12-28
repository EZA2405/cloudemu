set -e
f=docs/architecture-rules.md; cp $f /tmp/r.md
export CLOUDEMU_RATCHET_BASE=origin/development
run() { go test -count=1 -run '^TestGuardDeferralsOwnerApproved$' ./internal/archguard; }
run
echo '| def-zz-break-check | - | what | go.mod:1 | why | there | - |' >> $f
if run; then echo "the added gap passed"; exit 1; fi
cp /tmp/r.md $f

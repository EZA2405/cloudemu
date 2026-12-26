set +e; set +o pipefail
CLOUDEMU_RATCHET_BASE=e3ba5cb3f49d6623b8a570180b0f4fa08de4e4d5 go test -count=1 ./internal/archguard ./internal/servetest/runcheck; echo "PR2BASE $?"
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard > /tmp/d1 2>&1; echo DEVHEAD; cat /tmp/d1
git worktree add -q /tmp/r1 e3ba5cb3f49d6623b8a570180b0f4fa08de4e4d5 && cd /tmp/r1 && CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard > /tmp/d2 2>&1; echo DEVBASE; cat /tmp/d2
norm() { grep "ratchet_test.go\|_test.go:" $1 | sed 's/^ *//' | sort -u; }
norm /tmp/d1 > /tmp/n1; norm /tmp/d2 > /tmp/n2; echo "COUNTS $(wc -l < /tmp/n1) $(wc -l < /tmp/n2)"; echo NEWLINES; comm -23 /tmp/n1 /tmp/n2; echo GONELINES; comm -13 /tmp/n1 /tmp/n2; echo END

set -e
git worktree add -q --detach /tmp/base 5e499e703
b() { (cd $1 && go test -run '^$' -bench BenchmarkSaveCPU -benchtime 30x -count 3 -benchmem ./server/serverkit | grep -E "^Benchmark" | sed "s/^/$2 /"); }
git log --oneline -1; git -C /tmp/base log --oneline -1
b /tmp/base base; b . new; b /tmp/base base; b . new

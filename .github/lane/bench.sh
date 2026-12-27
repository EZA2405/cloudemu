go test -count=1 -run ^$ -bench BenchmarkSaveCPU -benchtime 3x ./server/serverkit
go test -count=1 -run ^$ -bench BenchmarkSaveCPU -benchtime 10x -cpuprofile /tmp/c.out ./server/serverkit
go tool pprof -top -cum /tmp/c.out | head -60

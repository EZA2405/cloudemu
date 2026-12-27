go test -count=1 -v -run TestSaveSkipsEncodeOfUnchangedService ./persist
go test -count=1 -run ^$ -bench BenchmarkSaveCPU -benchtime 3x ./server/serverkit
go test -count=1 -run ^$ -bench BenchmarkSaveCPU -benchtime 20x ./server/serverkit

go build ./...
go vet ./...
golangci-lint run --timeout=9m --new-from-rev=03d5dcd95 ./persist/... ./server/serverkit/... ./providers/operations/... ./services/operations/... ./features/intercept/... ./server/azure ./cmd/cloudemu
test -z "$(gofmt -l persist server/serverkit providers/operations services/operations features/intercept server/azure cmd/cloudemu)"
go test -count=1 ./internal/archguard/... ./persist ./providers -run TestGuard
CLOUDEMU_RATCHET_BASE=03d5dcd95 go test -count=1 ./internal/archguard -run TestGuardRatchetsOnlyShrink
go generate ./features/intercept/... ./providers/operations/... ./services/operations/... && git diff --exit-code -- "*_gen.go"

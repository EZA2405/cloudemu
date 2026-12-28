CLOUDEMU_RATCHET_BASE=fc5b27b7f80e6b87afebf5af746f8b5ff63a5c9e go test -count=1 ./internal/archguard/... ./persist ./internal/snapshot ./internal/memstore ./providers/operations ./server/serverkit ./server
CLOUDEMU_RATCHET_BASE=ee7d7eb25f65aaef4386b0d4e44f970571a643c7 go test -count=1 -run TestGuardRatchetsOnlyShrink ./internal/archguard

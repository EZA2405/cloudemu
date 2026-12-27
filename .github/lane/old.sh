#!/usr/bin/env bash
# The new tests fail on the code before the fixes.
B=03d5dcd95ae22dadbd574bfe342d0d25615f6f54
bad=0
want_fail() { # <name> <go test args...>
  n=$1; shift
  if go test -count=1 "$@" > /tmp/$n.log 2>&1; then echo "UNEXPECTED PASS $n"; bad=1
  elif grep -q '^--- FAIL\|    --- FAIL' /tmp/$n.log; then echo "fails as wanted: $n"; grep -E '_test.go:|^--- FAIL' /tmp/$n.log | cut -c1-250 | head -8
  else echo "BUILD PROBLEM $n"; tail -20 /tmp/$n.log; bad=1; fi
}
back() { git checkout -q "$B" -- "$@"; }
back providers/aws/sts/session.go providers/aws/sts/sts.go providers/aws/sts/snapshot.go
want_fail sts-provider ./providers/aws/sts -run TestFixedSessionNeverAuthenticates
want_fail sts-wire ./server/aws -run TestSTSCredentialsGatedByEnforceAuth
want_fail sts-row ./cmd/cloudemu -run 'TestServeStateRoundTrip/graceful/aws/sts/two-roles'
back providers/gcp/gcs/snapshot.go
want_fail gcs-provider ./providers/gcp/gcs -run TestSnapshotRestoreNotificationsVersionsAndCounters
want_fail gcs-wire ./server/gcp/gcs -run TestSDKNoncurrentTimeSurvivesProviderRestore
back internal/memstore/store.go providers/gcp/pubsub/snapshot.go
want_fail raw-store ./internal/memstore -run TestLoadSnapshotKeepsNilRaw
want_fail raw-pubsub ./providers/gcp/pubsub -run TestSnapshotRestoreTopicUnsetFields
want_fail raw-tasks ./providers/gcp/cloudtasks -run TestSnapshotRestoreQueueUnsetFields
want_fail raw-binauthz ./providers/gcp/binaryauthorization -run TestSnapshotRestoreAttestorUnsetFields
want_fail raw-wire ./server/gcp -run TestRestoredResourcesKeepUnsetFieldsAbsent
want_fail raw-guard ./internal/archguard -run TestGuardSnapshotDecode
sed -i '/vertexaidriver.OperationService/d' server/gcp/gcp.go
want_fail vertex-guard ./server/gcp -run TestGuardLocationOperationRenderers
want_fail vertex-wire ./server/gcp/vertexai -run TestOperationPollAnswersTheCall
exit $bad

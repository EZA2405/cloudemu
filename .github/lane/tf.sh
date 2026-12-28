cd contrib/terraform && for l in aws azure gcp k8s oci; do CLOUDEMU_TF_LEG=$l go test -count=1 -run TestGuardEveryFixtureRuns . || exit 1; done
cd contrib/terraform && go test -count=1 -run "Catches$" .
cd contrib/terraform && golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 .

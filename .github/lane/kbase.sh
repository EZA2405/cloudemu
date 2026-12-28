set +e; T=$(git rev-parse HEAD); git checkout -q -f $(git merge-base HEAD origin/arch/pr3); git log -1 --format='BASE %h'
go test -count=1 -run TestGuardEveryRouteNeedsAuth ./server/serverkit 2>&1 | cut -c1-200 | tail -12; git checkout -q -f $T; echo HEAD
go test -count=1 ./server/serverkit 2>&1 | grep -v 'admin token' | cut -c1-200 | tail -12

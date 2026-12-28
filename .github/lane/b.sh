for m in . contrib/server contrib/realengine contrib/terraform contrib/testcontainers; do (cd $m && go mod tidy -diff) || exit 1; done

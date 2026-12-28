BASE=$(git merge-base HEAD origin/arch/pr3)
git diff --name-only $BASE HEAD -- server providers services | grep -v _test.go | xargs git checkout $BASE --
if go test -timeout 30m -count=1 ./server/aws ./server/gcp ./server/azure ./server/oci -run TestListPagesContinueAfterTheLastItem > /tmp/old.txt 2>&1; then echo "GREEN on the old code"; exit 1; fi
grep -E "^ *--- |^ok|^FAIL|list_pages_test" /tmp/old.txt

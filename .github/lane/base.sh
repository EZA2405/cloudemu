set -x
git worktree add -q /tmp/base 6a1b91617
cd /tmp/base
P="./server/azure/keyvault ./server/azure/servicebus ./server/azure/search ./server/azure/ai ./server/azure/notificationhubs"
if go test -count=1 -run 'TestErrorsGolden' $P > /tmp/base.log 2>&1; then echo "BASE GREEN"; else echo "BASE RED"; fi
grep -E '^(ok|FAIL|---|  +[-+l])' /tmp/base.log > /tmp/base.f || true
cd "$OLDPWD"
go test -count=1 -run 'TestErrorsGolden' $P > /tmp/head.log 2>&1 || true
grep -E '^(ok|FAIL|---|  +[-+l])' /tmp/head.log > /tmp/head.f || true
diff <(sed 's/[0-9.(]*s[)]*$//' /tmp/base.f) <(sed 's/[0-9.(]*s[)]*$//' /tmp/head.f) && echo "SAME AS BASE"

git checkout -q 4aa9dcf71 -- server/aws/aoss/policy_ops.go server/aws/aoss/lifecycle_ops.go providers/aws/aoss/policy.go providers/aws/aoss/lifecycle.go
git diff --stat 4aa9dcf71 -- providers/aws/aoss server/aws/aoss
echo OLD; go test ./providers/aws/aoss ./server/aws/aoss

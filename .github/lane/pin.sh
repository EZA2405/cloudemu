true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'SQSRefusals|CloudWatchLogsRefusals|ElastiCacheRefusals' ./server/aws -update-refusals
go test -count=1 -run 'SQSRefusals|CloudWatchLogsRefusals|ElastiCacheRefusals' ./server/aws
for s in sqs cloudwatchlogs elasticache; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND

go test -count=1 -run TestMetricDataRefusals ./server/aws -update-refusals
echo @@FILE; cat server/aws/testdata/refusals/metric_data.golden; echo @@FILEEND

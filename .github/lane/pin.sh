go vet ./server/aws
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'RDSRefusals|RedshiftRefusals|SecretsManagerRefusals' ./server/aws -update-refusals
go test -count=1 -run 'RDSRefusals|RedshiftRefusals|SecretsManagerRefusals' ./server/aws
for s in rds redshift secretsmanager; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND

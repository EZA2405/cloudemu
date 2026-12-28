set +e
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=
docker build -q -f contrib/server/Dockerfile -t eng . || exit 1
docker network create n >/dev/null
docker run -d --name d2 --network n -p 4567:4566 -p 4569:4569 -e CLOUDEMU_DB=postgres eng >/dev/null; sleep 6
aws --endpoint-url http://127.0.0.1:4567 rds create-db-instance --db-instance-identifier r1 --engine postgres --db-instance-class db.t3.micro --master-username me --allocated-storage 20 --query DBInstance.DBInstanceStatus 2>&1
PR=$(docker exec d2 cloudemu-server -h 2>&1 | grep -A1 -i gcp-project | tail -1); echo "$PR"
for p in cloudemu-project mock-project test-project; do curl -s -XPOST http://127.0.0.1:4569/v1/projects/$p/instances -H 'content-type: application/json' -d '{"name":"nopw","databaseVersion":"POSTGRES_15","region":"us-central1","settings":{"tier":"db-f1-micro"}}' | head -c 120; echo; done
sleep 3
for u in me postgres; do echo "-- $u / cloudemu from another container"; docker run --rm --network n -e PGPASSWORD=cloudemu postgres:17-alpine psql -h d2 -U $u -d postgres -c "create temp table o(l text)" -c "copy o from program 'id; hostname'" -c "table o" 2>&1 | grep -v Pull; done
true

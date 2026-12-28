set +e
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=
docker build -q -f contrib/server/Dockerfile -t eng . || exit 1
echo "== repo smoke"; bash contrib/server/smoke-engines.sh eng 2>&1 | tail -5
docker network create n >/dev/null
echo "== image default"; docker run -d --name d1 --network n eng >/dev/null; sleep 5; docker logs d1 2>&1 | head -30; docker exec d1 sh -c 'cat /proc/net/tcp /proc/net/tcp6 | awk "\$4==\"0A\"{print \$2}"'
echo "== engines on, ports not published"; docker run -d --name d2 --network n -p 4567:4566 -p 4569:4569 -e CLOUDEMU_DB=postgres -e CLOUDEMU_CACHE=redis eng >/dev/null; sleep 6
curl -s -XPOST http://127.0.0.1:4569/sql/v1beta4/projects/p/instances -H 'content-type: application/json' -d '{"name":"nopw","databaseVersion":"POSTGRES_15","region":"us-central1","settings":{"tier":"db-f1-micro"}}' | head -c 300; echo
curl -s -XPOST http://127.0.0.1:4569/v1/projects/p/instances -H 'content-type: application/json' -d '{"name":"nopw","databaseVersion":"POSTGRES_15","region":"us-central1","settings":{"tier":"db-f1-micro"}}' | head -c 200; echo
aws --endpoint-url http://127.0.0.1:4567 elasticache create-cache-cluster --cache-cluster-id c1 --engine redis --cache-node-type cache.t3.micro --num-cache-nodes 1 --query CacheCluster.CacheClusterId
aws --endpoint-url http://127.0.0.1:4567 elasticache create-replication-group --replication-group-id c2 --replication-group-description x --engine redis --cache-node-type cache.t3.micro --auth-token averylongtoken12345 --transit-encryption-enabled --query ReplicationGroup.NodeGroups 2>&1 | head -20
aws --endpoint-url http://127.0.0.1:4567 rds create-db-instance --db-instance-identifier r1 --engine postgres --db-instance-class db.t3.micro --master-username me --allocated-storage 20 --query DBInstance.DBInstanceStatus 2>&1
P="docker run --rm --network n -e PGPASSWORD=cloudemu postgres:17-alpine psql -h d2"
echo "-- other container as postgres with the built-in password"; $P -U postgres -d postgres -tAc "select current_user, usesuper from pg_user where usename=current_user" 2>&1
$P -U postgres -d postgres -c "create temp table o(l text)" -c "copy o from program 'id; hostname'" -c "table o" 2>&1
echo "-- engine admin from outside"; docker run --rm --network n -e PGPASSWORD=cloudemu_superuser postgres:17-alpine psql -h d2 -U cloudemu_superuser -d postgres -tAc 'select 1' 2>&1
for p in 6379 6380; do echo "-- redis $p without a password"; docker run --rm --network n redis:7-alpine redis-cli -h d2 -p $p SET k v 2>&1; done
true

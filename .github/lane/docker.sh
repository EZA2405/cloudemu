set +e +o pipefail; set -u
BASE=ee7d7eb25; W=/tmp/gate; mkdir -p $W; REPO=$PWD
git rev-parse -q --verify $BASE^{commit} >/dev/null || git fetch -q origin development
git worktree add -q --detach $W/src-base $BASE
docker build -q -t cloudemu/cloudemu . && docker build -q -t ghcr.io/stackshy/cloudemu:engines -f contrib/server/Dockerfile . || exit 1
docker tag cloudemu/cloudemu ghcr.io/stackshy/cloudemu:latest
(cd $W/src-base && docker build -q -t old:slim . && docker build -q -t old:engines -f contrib/server/Dockerfile .) || exit 1
cd $W; mkdir w; cd w
export AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER= AWS_EC2_METADATA_DISABLED=true AWS_ENDPOINT_URL=http://127.0.0.1:4566
health() { curl -s -m5 -w ' [%{http_code}]\n' http://127.0.0.1:4566/_cloudemu/health; }
buckets() { aws s3api list-buckets --query 'Buckets[].Name' --output text; }
run() { echo "\$ docker run $*"; docker rm -f cc >/dev/null 2>&1; docker run -d --name cc "$@" >/dev/null; for z in $(seq 40); do curl -s -m2 -o /dev/null http://127.0.0.1:4566/_cloudemu/health && break; [ "$(docker inspect -f '{{.State.Running}}' cc 2>/dev/null)" = true ] || break; sleep 0.5; done; docker inspect -f 'running={{.State.Running}} rc={{.State.ExitCode}}' cc; }
end() { docker stop -t 15 cc >/dev/null; docker inspect -f 'stopped rc={{.State.ExitCode}}' cc; docker logs cc 2>&1 | grep -v "^$\|^─\|^Point\|export AWS\|^Reset\|^Press\|WithEnd\|cloud.Conf\|standalone\|http" | cut -c1-400 | tail -6; docker rm cc >/dev/null; }
P="-p 4566:4566 -p 4568:4568 -p 4569:4569 -p 4570:4570"
for i in cloudemu/cloudemu ghcr.io/stackshy/cloudemu:engines; do run $P $i; health; curl -sk -w ' %{http_code}\n' https://127.0.0.1:4568/_cloudemu/health; curl -s -w ' %{http_code}\n' http://127.0.0.1:4569/_cloudemu/health; curl -sk -w ' %{http_code}\n' https://127.0.0.1:4570/version | tail -1; end; done
args() { case $1 in *engines) echo "--host 0.0.0.0 --persist --state-file /data/state.json";; *) echo "serve --host 0.0.0.0 --persist --state-file /data/state.json";; esac; }
n=0
for i in ghcr.io/stackshy/cloudemu:latest ghcr.io/stackshy/cloudemu:engines; do n=$((n+1)); A="$(args $i)"; [ $n = 1 ] && O=old:slim || O=old:engines
echo "=== $i named volume"; run -p 4566:4566 -v v$n:/data $i $A; aws s3 mb s3://aaaa; echo hi > f; aws s3 cp f s3://aaaa/k >/dev/null; health; end; run -p 4566:4566 -v v$n:/data $i $A; buckets; aws s3 cp s3://aaaa/k -; docker kill cc >/dev/null; docker rm cc >/dev/null; run -p 4566:4566 -v v$n:/data $i $A; buckets
echo "--- second container on same volume"; docker run --rm --name cc2 -v v$n:/data $i $A 2>&1 | tail -c 700; end
echo "=== $i bind dir (host user, 755)"; mkdir bd$n; run -p 4566:4566 -v $PWD/bd$n:/data $i $A; aws s3 mb s3://aaaa; health; end; ls -la bd$n; id -u
echo "--- with --user"; run --user $(id -u):$(id -g) -p 4566:4566 -v $PWD/bd$n:/data $i $A; aws s3 mb s3://aaaa; end; ls -la bd$n
echo "--- docker-created bind dir"; run -p 4566:4566 -v $PWD/auto$n:/data $i $A; aws s3 mb s3://aaaa; sleep 1; end
echo "=== $i bind file"; echo -n > sf$n.json; chmod 666 sf$n.json; run -p 4566:4566 -v $PWD/sf$n.json:/data/state.json $i $A; end
echo "--- base bind file"; run -p 4566:4566 -v $PWD/sf$n.json:/data/state.json $O $A; aws s3 mb s3://aaaa; end; ls -la sf$n.json
echo "--- head on it"; run -p 4566:4566 -v $PWD/sf$n.json:/data/state.json $i $A; end
echo "=== $i base volume upgrade"; run -p 4566:4566 -v o$n:/data $O $A; aws s3 mb s3://old; end; run -p 4566:4566 -v o$n:/data $i $A; end
echo "=== $i full disk"; run -p 4566:4566 --tmpfs /data:size=1m,mode=1777 $i $A --persist-interval 1s; aws s3 mb s3://aaaa; dd if=/dev/urandom of=big bs=1M count=4 2>/dev/null; aws s3 cp big s3://aaaa/big >/dev/null; sleep 4; health; end
echo "=== $i read-only volume"; run -p 4566:4566 -v v$n:/data:ro $i $A; end
echo "=== $i cli in container"; run -p 4566:4566 $i; [ $n = 1 ] && for x in "status" "doctor" "snapshot save s1" "snapshot list" "env" "start --persist"; do echo "\$ exec cloudemu $x"; docker exec cc cloudemu $x 2>&1 | head -c 700; done; end
done

echo "=== file bind over a volume"; echo -n > sfx.json; chmod 666 sfx.json; for I in cloudemu/cloudemu; do run -p 4566:4566 -v vx:/data -v $PWD/sfx.json:/data/state.json $I serve --host 0.0.0.0 --persist --state-file /data/state.json --persist-interval 2s; aws s3 mb s3://aaaa; sleep 4; health; end; done
exit 0

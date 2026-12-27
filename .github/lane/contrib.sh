set -e
for m in terraform testcontainers realengine dockerengine server; do (cd contrib/$m && go build ./... && go vet ./... && echo "contrib $m ok"); done

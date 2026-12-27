docker build -q -f contrib/server/Dockerfile -t cloudemu-engines:ci .
contrib/server/smoke-engines.sh cloudemu-engines:ci

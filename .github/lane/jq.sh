set -e
curl -s https://raw.githubusercontent.com/stackshy/cloudemu/development/docs/coverage/coverage.json | jq -r '.[] | . as $s | (.operations + [.optionalCapabilities[]?.operations[]])[] | select(.name | test("transact"; "i")) | "\(.name) \($s.providers)"'

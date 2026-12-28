package aws_test

import (
	"testing"

	"github.com/stackshy/cloudemu/v2/internal/drivertest"
	awsprovider "github.com/stackshy/cloudemu/v2/providers/aws"
	awsserver "github.com/stackshy/cloudemu/v2/server/aws"
)

// TestGuardServedWiringUsesRawMocksAWS checks that building the server wires no
// service's API into a mock.
func TestGuardServedWiringUsesRawMocksAWS(t *testing.T) {
	p := awsprovider.New()
	awsserver.NewFromProvider(p)

	drivertest.CheckWiringUsesRawMocks(t, p)
}

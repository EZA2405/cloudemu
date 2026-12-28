package servicebus_test

import (
	"context"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"github.com/stackshy/cloudemu/v2"
	azureserver "github.com/stackshy/cloudemu/v2/server/azure"
	mondriver "github.com/stackshy/cloudemu/v2/services/monitoring/driver"
)

// TestUnlockEffectsSDK checks that the metric of a sent message is there when
// the reply is.
func TestUnlockEffectsSDK(t *testing.T) {
	cloud := cloudemu.NewAzure()
	ts := httptest.NewServer(azureserver.New(azureserver.Drivers{ServiceBus: cloud.ServiceBus}))
	t.Cleanup(ts.Close)
	seedNamespace(t, ts)
	mustPut(t, ts, queueURL("q1"), `{}`)
	mustSend(t, ts, "q1", nil)

	ctx := context.Background()
	now := time.Now()
	got, err := cloud.Monitor.GetMetricData(ctx, mondriver.GetMetricInput{
		Namespace: "Microsoft.ServiceBus/namespaces", MetricName: "IncomingMessages",
		StartTime: now.Add(-time.Hour), EndTime: now.Add(time.Hour), Period: 60, Stat: "Sum",
	})
	require.NoError(t, err)
	require.NotEmpty(t, got.Values)
}

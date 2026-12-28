package pubsub_test

import (
	"context"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"
	"google.golang.org/api/option"
	pubsubv1 "google.golang.org/api/pubsub/v1"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	gcpserver "github.com/stackshy/cloudemu/v2/server/gcp"
)

// TestUnlockEffectsSDK checks that the metrics of a call are there when the
// reply is.
func TestUnlockEffectsSDK(t *testing.T) {
	cloud := cloudemu.NewGCP(config.WithGCPProjects("demo"))
	ts := httptest.NewServer(gcpserver.New(gcpserver.Drivers{PubSub: cloud.PubSub, Operations: cloud.Operations}))
	t.Cleanup(ts.Close)

	ctx := context.Background()
	svc, err := pubsubv1.NewService(ctx, option.WithEndpoint(ts.URL), option.WithoutAuthentication())
	require.NoError(t, err)

	const topic = "projects/demo/topics/orders"
	_, err = svc.Projects.Topics.Create(topic, &pubsubv1.Topic{}).Context(ctx).Do()
	require.NoError(t, err)

	_, err = svc.Projects.Topics.Publish(topic, &pubsubv1.PublishRequest{Messages: []*pubsubv1.PubsubMessage{{Data: "aGk="}}}).Context(ctx).Do()
	require.NoError(t, err)

	metrics, err := cloud.CloudMonitoring.ListMetrics(ctx, "pubsub.googleapis.com")
	require.NoError(t, err)
	require.Contains(t, metrics, "topic/send_message_operation_count")
}

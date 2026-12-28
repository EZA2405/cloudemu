package gcp

import (
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	mqdriver "github.com/stackshy/cloudemu/v2/services/messagequeue/driver"
	"github.com/stackshy/cloudemu/v2/services/storage/driver"
)

func TestProbeFailedWritesSendNothing(t *testing.T) {
	p := New(config.WithProjectID("p1"))
	t.Cleanup(func() { _ = p.PubSub.Close() })
	ctx := t.Context()
	must(t, p.GCS.CreateBucket(ctx, "b"))
	_, err := p.PubSub.CreateTopic(ctx, "c", &mqdriver.PubSubTopicSettings{})
	must(t, err)
	_, err = p.PubSub.CreateSubscription(ctx, "s", &mqdriver.PubSubSubscriptionSettings{Topic: "projects/p1/topics/c"})
	must(t, err)
	_, err = p.GCS.CreateNotificationConfig(ctx, "b", &driver.GCSNotificationConfig{Topic: "projects/p1/topics/c"})
	must(t, err)
	zero, bad := int64(0), int64(5)
	_, err = p.GCS.PutObjectGCS(ctx, "b", "k", []byte("1"), "", nil, nil, driver.GCSPrecondition{IfGenerationMatch: &zero})
	must(t, err)
	if _, err = p.GCS.PutObjectGCS(ctx, "b", "k", []byte("1"), "", nil, nil, driver.GCSPrecondition{IfGenerationMatch: &zero}); err == nil {
		t.Fatal("setup")
	}
	if err = p.GCS.DeleteObjectGCS(ctx, "b", "k", &bad, driver.GCSPrecondition{}); err == nil {
		t.Fatal("setup")
	}
	if _, err = p.GCS.UpdateObjectGCS(ctx, "b", "k", driver.GCSObjectUpdate{}, driver.GCSPrecondition{IfGenerationMatch: &zero}); err == nil {
		t.Fatal("setup")
	}
	m, err := p.PubSub.Pull(ctx, "s", 100)
	must(t, err)
	if len(m) != 1 {
		t.Errorf("EVENTS %d, want 1", len(m))
	}
}

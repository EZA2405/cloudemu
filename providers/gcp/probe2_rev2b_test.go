package gcp

import (
	"sync"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	mqdriver "github.com/stackshy/cloudemu/v2/services/messagequeue/driver"
	"github.com/stackshy/cloudemu/v2/services/storage/driver"
)

func TestProbeFailedWritesSendNothing(t *testing.T) {
	p := New(config.WithProjectID("p1"))
	t.Cleanup(func() { _ = p.PubSub.Close() })
	ctx := t.Context()
	must(t, p.GCS.CreateBucket(ctx, "bkt"))
	_, err := p.PubSub.CreateTopic(ctx, "chg", &mqdriver.PubSubTopicSettings{})
	must(t, err)
	_, err = p.PubSub.CreateSubscription(ctx, "sub", &mqdriver.PubSubSubscriptionSettings{Topic: "projects/p1/topics/chg"})
	must(t, err)
	_, err = p.GCS.CreateNotificationConfig(ctx, "bkt", &driver.GCSNotificationConfig{Topic: "projects/p1/topics/chg"})
	must(t, err)
	zero, bad := int64(0), int64(5)
	_, err = p.GCS.PutObjectGCS(ctx, "bkt", "k", []byte("1"), "", nil, nil, driver.GCSPrecondition{IfGenerationMatch: &zero})
	must(t, err)
	if _, err = p.GCS.PutObjectGCS(ctx, "bkt", "k", []byte("1"), "", nil, nil, driver.GCSPrecondition{IfGenerationMatch: &zero}); err == nil {
		t.Fatal("setup")
	}
	if err = p.GCS.DeleteObjectGCS(ctx, "bkt", "k", &bad, driver.GCSPrecondition{}); err == nil {
		t.Fatal("setup")
	}
	if _, err = p.GCS.UpdateObjectGCS(ctx, "bkt", "k", driver.GCSObjectUpdate{}, driver.GCSPrecondition{IfGenerationMatch: &zero}); err == nil {
		t.Fatal("setup")
	}
	m, err := p.PubSub.Pull(ctx, "sub", 100)
	must(t, err)
	if len(m) != 1 {
		t.Errorf("EVENTS %d, want 1", len(m))
	}
}

func TestProbeEventsUnderRace(t *testing.T) {
	p := New(config.WithProjectID("p1"))
	t.Cleanup(func() { _ = p.PubSub.Close() })
	ctx := t.Context()
	must(t, p.GCS.CreateBucket(ctx, "bkt"))
	_, err := p.PubSub.CreateTopic(ctx, "chg", &mqdriver.PubSubTopicSettings{})
	must(t, err)
	_, err = p.PubSub.CreateSubscription(ctx, "sub", &mqdriver.PubSubSubscriptionSettings{Topic: "projects/p1/topics/chg"})
	must(t, err)
	_, err = p.GCS.CreateNotificationConfig(ctx, "bkt", &driver.GCSNotificationConfig{Topic: "projects/p1/topics/chg"})
	must(t, err)
	var wg sync.WaitGroup
	for range 8 {
		wg.Go(func() {
			for j := range 25 {
				_ = p.GCS.PutObject(ctx, "bkt", "k", []byte("v"), "", nil)
				if j%3 == 0 {
					_ = p.GCS.DeleteObject(ctx, "bkt", "k")
				}
			}
		})
	}
	wg.Wait()
	_ = p.GCS.DeleteObject(ctx, "bkt", "k")
	n := map[string]int{}
	for {
		m, err := p.PubSub.Pull(ctx, "sub", 100)
		must(t, err)
		if len(m) == 0 {
			break
		}
		var acks []string
		for _, x := range m {
			n[x.Message.Attributes["eventType"]]++
			acks = append(acks, x.AckID)
		}
		_, err = p.PubSub.Acknowledge(ctx, "sub", acks)
		must(t, err)
	}
	if n["OBJECT_FINALIZE"] != 200 || n["OBJECT_DELETE"] != 200 {
		t.Errorf("EVENTS %v, want 200 and 200", n)
	}
}

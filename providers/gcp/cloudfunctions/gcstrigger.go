package cloudfunctions

import (
	"context"
	"encoding/json"
	"path"

	"github.com/stackshy/cloudemu/v2/internal/recursionguard"
	"github.com/stackshy/cloudemu/v2/services/serverless/driver"
)

// storageFilterBucket is the event filter that binds a 2nd gen Cloud Storage
// trigger to a bucket.
const storageFilterBucket = "bucket"

// gen2StorageEvent is the CloudEvent a 2nd gen storage trigger gets. Its data is
// the storage#object resource. Eventarc sends the attributes as ce- headers, but
// an in-process invoke carries only a payload, so this is the structured form.
type gen2StorageEvent struct {
	SpecVersion     string          `json:"specversion"`
	Type            string          `json:"type"`
	Source          string          `json:"source"`
	Subject         string          `json:"subject"`
	ID              string          `json:"id"`
	Time            string          `json:"time,omitempty"`
	DataContentType string          `json:"datacontenttype"`
	Data            json.RawMessage `json:"data"`
}

// InvokeForObjectEvent invokes every 2nd gen function whose event trigger names
// the bucket and event type. A 1st gen function hears of an object through a
// notification config and InvokeForTopic instead. A function that is missing or
// fails does not fail the object write.
//
// ctx carries the delivery depth: a function that writes to its own trigger
// bucket stops at recursionguard.MaxDepth.
//
//cloudemu:nointercept Cloud Storage delivers its events through it; the client operation is Invoke
func (m *Mock) InvokeForObjectEvent(ctx context.Context, bucket, eventType string, resource []byte) {
	depth := recursionguard.Depth(ctx)
	if depth >= recursionguard.MaxDepth {
		return
	}

	targets := m.storageTargets(ctx, bucket, eventType)
	if len(targets) == 0 {
		return
	}

	payload, err := storageEvent(bucket, eventType, resource)
	if err != nil {
		return
	}

	ctx = recursionguard.WithDepth(ctx, depth+1)

	for _, name := range targets {
		_, _ = m.Invoke(ctx, driver.InvokeInput{FunctionName: name, Payload: payload, InvokeType: "Event"})
	}
}

// storageTargets lists the short names of the 2nd gen functions with a storage
// trigger on bucket for eventType.
func (m *Mock) storageTargets(ctx context.Context, bucket, eventType string) (names []string) {
	fns, _ := m.ListGen2Functions(ctx) // best effort, like the delivery

	for i := range fns {
		if storageTriggerMatches(fns[i].EventTrigger, bucket, eventType) {
			names = append(names, path.Base(fns[i].Name))
		}
	}

	return names
}

func storageTriggerMatches(et *driver.Gen2EventTrigger, bucket, eventType string) bool {
	if et == nil || et.EventType != eventType {
		return false
	}

	for _, f := range et.EventFilters {
		if f.Attribute == storageFilterBucket {
			return f.Value == bucket
		}
	}

	return false
}

func storageEvent(bucket, eventType string, resource []byte) ([]byte, error) {
	var obj struct {
		Name       string `json:"name"`
		Generation string `json:"generation"`
		Updated    string `json:"updated"`
	}

	if err := json.Unmarshal(resource, &obj); err != nil {
		return nil, err
	}

	return json.Marshal(gen2StorageEvent{
		SpecVersion: "1.0",
		Type:        eventType,
		// The project of a bucket's event source is always "_".
		Source:          "//storage.googleapis.com/projects/_/buckets/" + bucket,
		Subject:         "objects/" + obj.Name,
		ID:              bucket + "/" + obj.Name + "/" + obj.Generation,
		Time:            obj.Updated,
		DataContentType: "application/json",
		Data:            resource,
	})
}

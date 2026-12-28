package ssm

import (
	"context"
	"testing"

	"github.com/stackshy/cloudemu/v2/errors"
	ssmdriver "github.com/stackshy/cloudemu/v2/services/parameterstore/driver"
)

// TestResourceTags: a parameter and a document are tagged by their type and
// name, another taggable type has no resources, and any other type is refused.
func TestResourceTags(t *testing.T) {
	ctx := context.Background()
	m := newMock()
	createDoc(t, m, "tagged", shellDocYAML, "YAML")

	if _, _, err := m.PutParameter(ctx, ssmdriver.PutConfig{Name: "tagged", Value: "v"}); err != nil {
		t.Fatal(err)
	}

	for _, kind := range []string{"Parameter", "Document"} {
		if err := m.AddTagsToResource(ctx, kind, "tagged", map[string]string{"a": kind, "b": "2"}); err != nil {
			t.Fatalf("%s: add: %v", kind, err)
		}

		if err := m.RemoveTagsFromResource(ctx, kind, "tagged", []string{"b"}); err != nil {
			t.Fatalf("%s: remove: %v", kind, err)
		}

		tags, err := m.ListTagsForResource(ctx, kind, "tagged")
		if err != nil || len(tags) != 1 || tags["a"] != kind {
			t.Errorf("%s: tags = %v, %v, want only a", kind, tags, err)
		}
	}

	for kind, reason := range map[string]string{
		"OpsItem": "InvalidResourceId", "": "InvalidResourceType", "Bucket": "InvalidResourceType",
	} {
		_, err := m.ListTagsForResource(ctx, kind, "tagged")

		for _, err := range []error{
			err, m.AddTagsToResource(ctx, kind, "tagged", nil), m.RemoveTagsFromResource(ctx, kind, "tagged", nil),
		} {
			if errors.ReasonOf(err) != reason {
				t.Errorf("type %q: err = %v, want reason %s", kind, err, reason)
			}
		}
	}
}

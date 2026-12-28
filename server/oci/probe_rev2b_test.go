package oci_test

import (
	"net/http"
	"testing"
)

func TestProbeMetricMissingCompartment(t *testing.T) {
	h := newContainerHost(t)
	st, ans := h.do(http.MethodPost, "/20180401/metrics", map[string]any{"metricData": []map[string]any{{
		"namespace": "ns", "name": "m", "compartmentId": missingCompartment, "dimensions": map[string]string{"a": "b"},
		"datapoints": []map[string]any{{"timestamp": "2026-12-28T00:00:00Z", "value": 1}},
	}}})
	if st == http.StatusOK {
		t.Errorf("METRIC accepted: %d %s", st, ans)
	} else {
		t.Logf("%d %s", st, ans)
	}
}

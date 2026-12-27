package main

import (
	"encoding/json"
	"testing"

	"github.com/stackshy/cloudemu/v2/internal/servetest"
)

func TestZZMeasure(t *testing.T) {
	runServeRows(t, []serveRow{{Name: "m", Leg: servetest.LegAWS, Run: func(t *testing.T, inst *servetest.Instance) error {
		c, err := scaleObject(t.Context(), inst)
		if err != nil {
			return err
		}
		done := 0
		for _, n := range []int{2000, 20000, 40000} {
			if _, err := timedGets(t.Context(), c, n-done); err != nil {
				return err
			}
			done = n
			seg, err := cloudWatchSegment(t.Context(), inst)
			if err != nil {
				return err
			}
			var d struct{ Metrics []map[string]json.RawMessage }
			if err := json.Unmarshal([]byte(seg), &d); err != nil {
				return err
			}
			t.Logf("MEASURE gets=%d segment=%d", n, len(seg))
			for _, m := range d.Metrics {
				var pts []json.RawMessage
				_ = json.Unmarshal(m["points"], &pts)
				t.Logf("MEASURE   %s points=%d bytes=%d", m["name"], len(pts), len(m["points"]))
			}
		}
		return nil
	}}})
}

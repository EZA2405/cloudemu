package cloudwatch

import (
	"regexp"

	"github.com/stackshy/cloudemu/v2/internal/monitoring/metricmath"
	"github.com/stackshy/cloudemu/v2/services/monitoring/driver"
)

// Limits from the API reference.
const (
	maxDetectorDimensions   = 30
	maxExcludedTimeRanges   = 10
	maxMetricTimezoneLength = 50
)

// detectorStatPattern is the part of the Stat pattern of the API reference
// that covers the standard statistics, percentiles and trimmed statistics.
var detectorStatPattern = regexp.MustCompile(
	`^((SampleCount|Average|Sum|Minimum|Maximum|IQM|(p|tc|tm|ts|wm)(\d{1,2}(\.\d{0,10})?|100))(_E|_L|_H)?|(TM|TC|TS|WM|PR)\(.+\))$`)

type singleMetricAnomalyDetectorCBR struct {
	AccountID  string         `cbor:"AccountId,omitempty"`
	Namespace  string         `cbor:"Namespace,omitempty"`
	MetricName string         `cbor:"MetricName,omitempty"`
	Dimensions []dimensionCBR `cbor:"Dimensions,omitempty"`
	Stat       string         `cbor:"Stat,omitempty"`
}

// validateSingleDetector checks a detector on one metric.
func validateSingleDetector(s *driver.AnomalyDetector) error {
	for _, f := range []struct{ name, v string }{{"Namespace", s.Namespace}, {"MetricName", s.MetricName}, {"Stat", s.Stat}} {
		if f.v == "" {
			return refuse(reasonMissingParameter, "The parameter "+f.name+" is required.")
		}
	}

	if !detectorStatPattern.MatchString(s.Stat) {
		return refuse(reasonParameterValue, "The value "+s.Stat+" for parameter Stat is not valid.")
	}

	if len(s.Dimensions) > maxDetectorDimensions {
		return refuse(reasonParameterValue, "A detector can have at most 30 dimensions.")
	}

	return nil
}

// validateMathDetector checks a metric-math detector's query list the way
// PutMetricAlarm checks an alarm's.
func validateMathDetector(queries []driver.MetricDataQuery) error {
	if err := validateQueryCounts(queries); err != nil {
		return err
	}

	ids, err := metricQueryIDs(queries)
	if err != nil {
		return err
	}

	if len(metricmath.Watched(queries, "")) != 1 {
		return refuse(reasonValidation, "Exactly one element of the metrics list should return data.")
	}

	for i := range queries {
		if _, isBand := metricmath.BandInput(queries[i].Expression); isBand {
			return refuse(reasonValidation,
				"Error in expression '"+queries[i].ID+"': ANOMALY_DETECTION_BAND cannot be used in an anomaly detector.")
		}
	}

	if err := expressionRefsKnown(queries, ids); err != nil {
		return err
	}

	if id, ok := metricmath.Cycle(queries); ok {
		return refuse(reasonValidation, "Error in expression '"+id+"': Circular dependency in the metrics list.")
	}

	if err := metricmath.Validate(queries, metricmath.ValidateOptions{Detector: true}); err != nil {
		return refuse(reasonValidation, err.Error())
	}

	return nil
}

// validateDetector checks which metric a detector models.
func validateDetector(d *driver.AnomalyDetector) error {
	if len(d.Metrics) > 0 {
		return validateMathDetector(d.Metrics)
	}

	return validateSingleDetector(d)
}

// validateDetectorConfiguration checks the training configuration.
func validateDetectorConfiguration(d *driver.AnomalyDetector) error {
	if len(d.ExcludedTimeRanges) > maxExcludedTimeRanges {
		return refuse(reasonLimitExceeded, "You can specify as many as 10 excluded time ranges.")
	}

	if len(d.MetricTimezone) > maxMetricTimezoneLength {
		return refuse(reasonParameterValue, "The value for parameter MetricTimezone is too long.")
	}

	for _, r := range d.ExcludedTimeRanges {
		if r.StartTime.IsZero() || r.EndTime.IsZero() || !r.StartTime.Before(r.EndTime) {
			return refuse(reasonParameterValue, "Each excluded time range needs a StartTime before its EndTime.")
		}
	}

	return nil
}

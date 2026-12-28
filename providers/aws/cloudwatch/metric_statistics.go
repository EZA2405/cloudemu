package cloudwatch

import (
	"context"
	"sort"
	"strconv"

	"github.com/stackshy/cloudemu/v2/internal/monitoring/alarmeval"
	"github.com/stackshy/cloudemu/v2/services/monitoring/driver"
)

var _ driver.MetricStatisticsReader = (*Mock)(nil)

// maxExtendedStatistics is the most ExtendedStatistics one request may ask for.
const maxExtendedStatistics = 10

// validateStatistics applies the GetMetricStatistics rule: "you must specify
// either Statistics or ExtendedStatistics, but not both". ExtendedStatistics
// holds percentiles from p0.0 to p100 only.
func validateStatistics(in *driver.MetricStatisticsInput) error {
	switch {
	case len(in.Statistics) > 0 && len(in.ExtendedStatistics) > 0:
		return refuse(reasonParameterCombination,
			"Must specify either Statistics or ExtendedStatistics, but not both.")
	case len(in.Statistics) == 0 && len(in.ExtendedStatistics) == 0:
		return refuse(reasonMissingParameter, "Must specify either Statistics or ExtendedStatistics.")
	case len(in.ExtendedStatistics) > maxExtendedStatistics:
		return refuse(reasonParameterValue, "The collection ExtendedStatistics must not have more than "+
			strconv.Itoa(maxExtendedStatistics)+" members.")
	}

	for _, s := range in.ExtendedStatistics {
		if !alarmeval.IsPercentile(s) {
			return refuse(reasonParameterValue, "The value "+s+
				" for parameter ExtendedStatistics is not supported. Specify a percentile between p0.0 and p100.")
		}
	}

	return nil
}

// requestedStat is one statistic a GetMetricStatistics request asks for.
type requestedStat struct {
	name     string
	extended bool
}

func requestedStats(in *driver.MetricStatisticsInput) []requestedStat {
	out := make([]requestedStat, 0, len(in.Statistics)+len(in.ExtendedStatistics))

	for _, s := range in.Statistics {
		out = append(out, requestedStat{name: s})
	}

	for _, s := range in.ExtendedStatistics {
		out = append(out, requestedStat{name: s, extended: true})
	}

	return out
}

// GetMetricStatistics reads every requested statistic of a metric. AWS keeps
// data put with different units apart, so an empty Unit gives one datapoint per
// unit.
func (m *Mock) GetMetricStatistics(ctx context.Context, in *driver.MetricStatisticsInput) ([]driver.MetricStatistics, error) {
	if err := validateStatistics(in); err != nil {
		return nil, err
	}

	// Period is required, so zero is out of range here.
	if err := m.ValidatePeriod("Period", in.Period); err != nil {
		return nil, err
	}

	q := driver.GetMetricInput{
		Namespace: in.Namespace, MetricName: in.MetricName, Dimensions: in.Dimensions,
		StartTime: in.StartTime, EndTime: in.EndTime, Period: in.Period, Unit: in.Unit,
	}

	units := []string{in.Unit}
	if in.Unit == "" {
		units = m.MetricUnits(ctx, &q)
	}

	acc := newDatapointAcc()

	for _, unit := range units {
		q.Unit = unit

		for _, stat := range requestedStats(in) {
			q.Stat = stat.name

			res, err := m.GetMetricData(ctx, q)
			if err != nil {
				return nil, err
			}

			acc.add(res, stat, unit)
		}
	}

	return acc.datapoints(), nil
}

// datapointKey is one datapoint slot. Data with different units at the same
// timestamp are separate datapoints.
type datapointKey struct {
	ts   int64
	unit string
}

// datapointAcc merges one result per statistic into one datapoint per
// timestamp and unit, so each datapoint carries every requested statistic.
type datapointAcc struct {
	byKey map[datapointKey]*driver.MetricStatistics
	order []datapointKey
}

func newDatapointAcc() *datapointAcc {
	return &datapointAcc{byKey: map[datapointKey]*driver.MetricStatistics{}}
}

// add merges one statistic's result of the data with unit.
func (a *datapointAcc) add(res *driver.MetricDataResult, stat requestedStat, unit string) {
	for i := range res.Timestamps {
		ts := res.Timestamps[i].UTC()
		key := datapointKey{ts: ts.UnixNano(), unit: unit}

		dp, ok := a.byKey[key]
		if !ok {
			dp = &driver.MetricStatistics{Timestamp: ts, Unit: unit}
			a.byKey[key] = dp
			a.order = append(a.order, key)
		}

		setStat(dp, stat, res.Values[i])
	}
}

// datapoints returns the merged datapoints oldest first, then by unit.
func (a *datapointAcc) datapoints() []driver.MetricStatistics {
	sort.Slice(a.order, func(i, j int) bool {
		if a.order[i].ts != a.order[j].ts {
			return a.order[i].ts < a.order[j].ts
		}

		return a.order[i].unit < a.order[j].unit
	})

	out := make([]driver.MetricStatistics, 0, len(a.order))
	for _, key := range a.order {
		out = append(out, *a.byKey[key])
	}

	return out
}

func setStat(dp *driver.MetricStatistics, stat requestedStat, value float64) {
	v := value

	if stat.extended {
		if dp.ExtendedStatistics == nil {
			dp.ExtendedStatistics = map[string]float64{}
		}

		dp.ExtendedStatistics[stat.name] = v

		return
	}

	switch stat.name {
	case "Sum":
		dp.Sum = &v
	case "Minimum":
		dp.Minimum = &v
	case "Maximum":
		dp.Maximum = &v
	case "SampleCount":
		dp.SampleCount = &v
	default:
		dp.Average = &v
	}
}

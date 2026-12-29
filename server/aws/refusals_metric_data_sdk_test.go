package aws_test

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/cloudwatch"
	cwtypes "github.com/aws/aws-sdk-go-v2/service/cloudwatch/types"
)

func metricReadRefusals() []refusal {
	type input = cloudwatch.GetMetricDataInput

	read := func(name string, change func(in *input)) refusal {
		return refusal{"read " + name, func(ctx context.Context, cfg aws.Config) error {
			now := time.Unix(1700000000, 0)
			in := &input{
				StartTime: aws.Time(now.Add(-time.Hour)), EndTime: aws.Time(now),
				MetricDataQueries: []cwtypes.MetricDataQuery{statQuery("m1", 60, "Sum")},
			}
			change(in)

			_, err := cloudwatch.NewFromConfig(cfg).GetMetricData(ctx, in)

			return err
		}}
	}
	queries := func(q ...cwtypes.MetricDataQuery) func(in *input) {
		return func(in *input) { in.MetricDataQueries = q }
	}
	expression := func(text string) cwtypes.MetricDataQuery {
		return cwtypes.MetricDataQuery{Id: aws.String("e1"), Expression: aws.String(text)}
	}
	badPeriod := expression("m1 * 2")
	badPeriod.Period = aws.Int32(7)

	return []refusal{
		read("order", func(in *input) { in.ScanBy = "Random" }),
		read("token", func(in *input) { in.NextToken = aws.String("x") }),
		read("too many queries", queries(manyQueries(501, func(id string) cwtypes.MetricDataQuery { return statQuery(id, 60, "Sum") })...)),
		read("period", queries(statQuery("m1", 45, "Sum"))),
		read("expression period", queries(statQuery("m1", 60, "Sum"), badPeriod)),
		read("search period", queries(expression("SEARCH('m', 'Sum', 45)"))),
		read("function", queries(expression("FOO(m1)"))),
		read("reference", queries(expression("m2 * 2"))),
		read("syntax", queries(expression("1 +"))),
	}
}

func widgetRefusals() []refusal {
	image := func(name, widget, format string) refusal {
		return refusal{"widget " + name, func(ctx context.Context, cfg aws.Config) error {
			in := &cloudwatch.GetMetricWidgetImageInput{MetricWidget: aws.String(widget)}
			if format != "" {
				in.OutputFormat = aws.String(format)
			}

			_, err := cloudwatch.NewFromConfig(cfg).GetMetricWidgetImage(ctx, in)

			return err
		}}
	}
	metrics := func(rows string) string { return `{"metrics":[` + rows + `]}` }

	const row = `["N","M"]`

	return []refusal{
		image("empty", "", ""),
		image("format", metrics(row), "svg"),
		image("raw image", metrics(row), "image/png"),
		image("size", strings.Repeat("x", 100*1024+1), ""),
		image("json", "{", ""),
		image("no metrics", metrics(""), ""),
		image("too many metrics", metrics(strings.Repeat(row+",", 100)+row), ""),
		image("view", `{"metrics":[["N","M"]],"view":"donut"}`, ""),
		image("width", `{"metrics":[["N","M"]],"width":0}`, ""),
		image("height", `{"metrics":[["N","M"]],"height":2001}`, ""),
		image("start", `{"metrics":[["N","M"]],"start":"yesterday"}`, ""),
		image("end before start", `{"metrics":[["N","M"]],"start":"-PT1H","end":"-PT2H"}`, ""),
		image("period", `{"metrics":[["N","M"]],"period":61}`, ""),
		image("row period", metrics(`["N","M",{"period":61}]`), ""),
		image("options first", metrics(`[{"stat":"Sum"},"N","M"]`), ""),
		image("options type", metrics(`["N","M",{"stat":1}]`), ""),
		image("number", metrics(`["N",5]`), ""),
		image("dot", metrics(`[".","M"]`), ""),
		image("odd row", metrics(`["N","M","Host"]`), ""),
		image("expression with metric", metrics(`["N","M",{"expression":"1"}]`), ""),
		image("id twice", metrics(`["N","M",{"id":"m1"}],["N","O",{"id":"m1"}]`), ""),
		image("expression", metrics(`[{"expression":"FOO(m1)"}]`), ""),
		image("search period", metrics(`[{"expression":"SEARCH('{N,Host}','Sum',45)"}]`), ""),
	}
}

func TestMetricDataRefusals(t *testing.T) {
	checkRefusals(t, "metric_data", append(metricReadRefusals(), widgetRefusals()...))
}

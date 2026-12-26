package s3

import (
	"context"
	"strings"
	"time"

	mondriver "github.com/stackshy/cloudemu/v2/services/monitoring/driver"
	"github.com/stackshy/cloudemu/v2/services/storage/driver"
)

// requestMetricNamespace holds the CloudWatch request metrics of S3.
// https://docs.aws.amazon.com/AmazonS3/latest/userguide/metrics-dimensions.html
const requestMetricNamespace = "AWS/S3"

// The first status of the client and of the server errors.
const (
	clientErrors = 400
	serverErrors = 500
)

// The request metrics that count one kind of request.
const (
	metricGetRequests    = "GetRequests"
	metricPutRequests    = "PutRequests"
	metricDeleteRequests = "DeleteRequests"
	metricHeadRequests   = "HeadRequests"
	metricPostRequests   = "PostRequests"
	metricListRequests   = "ListRequests"
)

// requestMetrics is the metric that counts an operation. Every other operation
// counts in AllRequests only.
//
//nolint:gochecknoglobals // static lookup table
var requestMetrics = map[string]string{
	"GetObject": metricGetRequests, "GetObjectAttributes": metricGetRequests, "GetObjectTagging": metricGetRequests,
	"GetObjectRetention": metricGetRequests, "GetObjectLegalHold": metricGetRequests, "GetObjectAcl": metricGetRequests,
	"ListParts": metricGetRequests,

	"PutObject": metricPutRequests, "CopyObject": metricPutRequests,
	"UploadPart": metricPutRequests, "UploadPartCopy": metricPutRequests, "PutObjectTagging": metricPutRequests,
	"PutObjectRetention": metricPutRequests, "PutObjectLegalHold": metricPutRequests, "PutObjectAcl": metricPutRequests,

	"DeleteObject": metricDeleteRequests, "DeleteObjects": metricDeleteRequests,
	"DeleteObjectTagging": metricDeleteRequests, "AbortMultipartUpload": metricDeleteRequests,

	"HeadObject": metricHeadRequests, "HeadBucket": metricHeadRequests,

	"CreateMultipartUpload": metricPostRequests, "CompleteMultipartUpload": metricPostRequests, "RestoreObject": metricPostRequests,

	"ListObjects": metricListRequests, "ListObjectVersions": metricListRequests,
}

// RecordRequestMetrics implements driver.RequestMetricsRecorder: it puts the
// CloudWatch request metrics of one request once for every metrics
// configuration of the bucket it matches, and none for a bucket without one.
//
//cloudemu:nointercept the sink the server reports every request to; no AWS operation
func (m *Mock) RecordRequestMetrics(ctx context.Context, bucket, key, op string, res driver.RequestResult) {
	if m.monitoring == nil {
		return
	}

	bkt, ok := m.buckets.Get(bucket)
	if !ok {
		return
	}

	for _, cfg := range bkt.config.Load().metrics {
		if !bkt.matchesFilter(cfg.Filter, key) {
			continue
		}

		dims := map[string]string{dimBucketName: bucket, "FilterId": cfg.ID}
		_ = m.monitoring.PutMetricData(ctx, requestData(op, res, dims, m.opts.Clock.Now()))
	}
}

// matchesFilter reports whether a request for key passes f. A bucket-level
// request, which has no key, passes no filter. The tags are those the object
// has after the request, so a tag filter never matches a deleted object, and
// no request comes through an access point.
func (b *bucketMeta) matchesFilter(f *driver.MetricsFilter, key string) bool {
	if f == nil {
		return true
	}

	if key == "" || f.AccessPointARN != "" || (f.Prefix != nil && !strings.HasPrefix(key, *f.Prefix)) {
		return false
	}

	if len(f.Tags) == 0 {
		return true
	}

	obj, ok := b.objects.Get(key)
	if !ok {
		return false
	}

	for k, want := range f.Tags {
		if got, ok := obj.Tags[k]; !ok || got != want {
			return false
		}
	}

	return true
}

// requestData is the datapoints of one request. The error metrics are 0 or 1
// for every request, so their average is the error rate.
func requestData(op string, res driver.RequestResult, dims map[string]string, now time.Time) []mondriver.MetricDatum {
	datum := func(name string, value float64, unit string) mondriver.MetricDatum {
		return mondriver.MetricDatum{
			Namespace: requestMetricNamespace, MetricName: name, Value: value, Unit: unit, Dimensions: dims, Timestamp: now,
		}
	}

	data := []mondriver.MetricDatum{
		datum("AllRequests", 1, "Count"),
		datum("4xxErrors", boolCount(res.Status >= clientErrors && res.Status < serverErrors), "Count"),
		datum("5xxErrors", boolCount(res.Status >= serverErrors), "Count"),
		datum("FirstByteLatency", milliseconds(res.FirstByte), "Milliseconds"),
		datum("TotalRequestLatency", milliseconds(res.Total), "Milliseconds"),
	}

	if name, ok := requestMetrics[op]; ok {
		data = append(data, datum(name, 1, "Count"))
	}

	if res.BytesReceived > 0 {
		data = append(data, datum("BytesUploaded", float64(res.BytesReceived), "Bytes"))
	}

	if res.BytesSent > 0 {
		data = append(data, datum("BytesDownloaded", float64(res.BytesSent), "Bytes"))
	}

	return data
}

func boolCount(b bool) float64 {
	if b {
		return 1
	}

	return 0
}

func milliseconds(d time.Duration) float64 { return float64(d) / float64(time.Millisecond) }

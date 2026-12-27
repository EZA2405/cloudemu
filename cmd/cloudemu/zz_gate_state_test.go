package main

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"math/rand"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	ddbtypes "github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/sqs"

	"github.com/stackshy/cloudemu/v2/internal/servetest"
)

func gateHTTP(ctx context.Context, method, url, body string) (int, string, error) {
	req, err := http.NewRequestWithContext(ctx, method, url, strings.NewReader(body))
	if err != nil {
		return 0, "", err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return 0, "", err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	return resp.StatusCode, string(b), err
}

// value n: a body whose size and bytes follow from n.
func gateBody(n int) []byte {
	size := 10 + (n%5)*1300000
	return append([]byte(fmt.Sprintf("%d|", n)), bytes.Repeat([]byte{byte('a' + n%26)}, size)...)
}

func gateParse(b []byte) (int, error) {
	i := bytes.IndexByte(b, '|')
	if i < 0 {
		return 0, fmt.Errorf("no number in %d bytes", len(b))
	}
	n, err := strconv.Atoi(string(b[:i]))
	if err != nil {
		return 0, err
	}
	if !bytes.Equal(b, gateBody(n)) {
		return 0, fmt.Errorf("body of %d is mixed: %d bytes", n, len(b))
	}
	return n, nil
}

type gateState struct{ d, s, g int }

func gateRead(ctx context.Context, inst *servetest.Instance) (st gateState, missing string, err error) {
	o, err := awsDynamoDB(inst).GetItem(ctx, &dynamodb.GetItemInput{TableName: aws.String("gate"), Key: map[string]ddbtypes.AttributeValue{"id": &ddbtypes.AttributeValueMemberS{Value: "c"}}})
	if err != nil {
		if strings.Contains(err.Error(), "ResourceNotFound") {
			return st, "table", nil
		}
		return st, "", err
	}
	if v, ok := o.Item["n"].(*ddbtypes.AttributeValueMemberN); ok {
		st.d, _ = strconv.Atoi(v.Value)
	}
	if so, err := awsS3(inst).GetObject(ctx, &s3.GetObjectInput{Bucket: aws.String("gate"), Key: aws.String("k")}); err == nil {
		b, rerr := io.ReadAll(so.Body)
		if rerr != nil {
			return st, "", rerr
		}
		if st.s, err = gateParse(b); err != nil {
			return st, "", err
		}
	} else if !strings.Contains(err.Error(), "NoSuch") {
		return st, "", err
	}
	code, body, err := gateHTTP(ctx, "GET", inst.URL[servetest.GCP]+"/storage/v1/b/gate/o/k?alt=media", "")
	if err != nil {
		return st, "", err
	}
	if code == 200 {
		if st.g, err = gateParse([]byte(body)); err != nil {
			return st, "", err
		}
	} else if code != 404 {
		return st, "", fmt.Errorf("gcs %d %s", code, body)
	}
	return st, "", nil
}

func TestGateKill(t *testing.T) {
	const lanes, kills = 8, 25
	var total, saved, first atomic.Int64
	t.Run("lanes", func(t *testing.T) {
		for lane := range lanes {
			t.Run(strconv.Itoa(lane), func(t *testing.T) {
				t.Parallel()
				strategy, flags := "on-request", []string{}
				if lane%2 == 1 {
					strategy, flags = "scheduled", []string{"--persist-interval", "120ms"}
				}
				inst := servetest.Start(t, servetest.WithLeg(servetest.LegOther), servetest.WithProviders(servetest.AWS, servetest.GCP), servetest.WithPersist(strategy), servetest.WithFlags(flags...))
				rnd := rand.New(rand.NewSource(int64(lane) + 77))
				ctx := context.Background()
				n := 0
				var ackAt sync.Map
				for k := range kills {
					wctx, cancel := context.WithCancel(ctx)
					done := make(chan struct{})
					start := n
					go func() {
						defer close(done)
						ddb, s3c := awsDynamoDB(inst), awsS3(inst)
						if start == 0 {
							_, _ = ddb.CreateTable(wctx, &dynamodb.CreateTableInput{TableName: aws.String("gate"), BillingMode: ddbtypes.BillingModePayPerRequest,
								AttributeDefinitions: []ddbtypes.AttributeDefinition{{AttributeName: aws.String("id"), AttributeType: ddbtypes.ScalarAttributeTypeS}},
								KeySchema:            []ddbtypes.KeySchemaElement{{AttributeName: aws.String("id"), KeyType: ddbtypes.KeyTypeHash}}})
							_, _ = s3c.CreateBucket(wctx, &s3.CreateBucketInput{Bucket: aws.String("gate")})
							if c, b, err := gateHTTP(wctx, "POST", inst.URL[servetest.GCP]+"/storage/v1/b?project=cloudemu-local", `{"name":"gate"}`); c != 200 && wctx.Err() == nil {
								t.Logf("gcs bucket %d %s %v", c, b, err)
							}
						}
						for i := start + 1; wctx.Err() == nil; i++ {
							n = i
							if _, err := ddb.PutItem(wctx, &dynamodb.PutItemInput{TableName: aws.String("gate"), Item: map[string]ddbtypes.AttributeValue{
								"id": &ddbtypes.AttributeValueMemberS{Value: "c"}, "n": &ddbtypes.AttributeValueMemberN{Value: strconv.Itoa(i)}}}); err != nil {
								return
							}
							if _, err := s3c.PutObject(wctx, &s3.PutObjectInput{Bucket: aws.String("gate"), Key: aws.String("k"), Body: bytes.NewReader(gateBody(i))}); err != nil {
								return
							}
							if code, b, err := gateHTTP(wctx, "POST", inst.URL[servetest.GCP]+"/upload/storage/v1/b/gate/o?uploadType=media&name=k", string(gateBody(i))); err != nil || code != 200 {
								if wctx.Err() == nil && err == nil {
									t.Errorf("gcs put %d %.200s", code, b)
								}
								return
							}
							ackAt.Store(i, time.Now())
						}
					}()
					time.Sleep(time.Duration(rnd.Intn([]int{400, 1400, 2500}[k%3])) * time.Millisecond)
					killAt := time.Now()
					inst.Stop(servetest.StopCrash)
					cancel()
					<-done
					inst.Restart2(t)
					total.Add(1)
					st, missing, err := gateRead(ctx, inst)
					if err != nil {
						t.Fatalf("kill %d: %v", k, err)
					}
					// newest value acknowledged 3 s before the kill
					must := 0
					ackAt.Range(func(i, at any) bool {
						if killAt.Sub(at.(time.Time)) > 3*time.Second && i.(int) > must {
							must = i.(int)
						}
						return true
					})
					switch {
					case missing != "":
						first.Add(1)
						if must > 0 {
							t.Errorf("kill %d: nothing saved, want %d", k, must)
						}
						n = 0
						ackAt.Clear()
						if err := inst.Admin().Reset(ctx); err != nil {
							t.Fatal(err)
						}
						continue
					case !(st.d >= st.s && st.s >= st.g && st.g >= st.d-1) && start > 0, st.d < must:
						t.Errorf("kill %d: state never existed or too old: %+v, want >= %d", k, st, must)
					}
					saved.Add(1)
					t.Logf("kill %d: %+v", k, st)
					n = st.g
					ackAt.Clear()
					if k%4 == 3 { // a first save next time
						inst.Stop(servetest.StopCrash)
						_ = os.Remove(inst.StateFile)
						_ = os.RemoveAll(inst.StateFile + ".d")
						inst.Restart2(t)
						n = 0
					}
				}
				tmp, _ := filepath.Glob(filepath.Join(filepath.Dir(inst.StateFile), ".*tmp*"))
				var files []string
				_ = filepath.WalkDir(inst.StateFile+".d", func(p string, e os.DirEntry, err error) error {
					if err == nil && !e.IsDir() && strings.Contains(e.Name(), "tmp") {
						files = append(files, p)
					}
					return nil
				})
				t.Logf("lane %d: %d temp manifests next to the state file, %d temp files in .d, last %d", lane, len(tmp), len(files), n)
			})
		}
	})
	t.Logf("GATE kills=%d restored=%d empty-first=%d", total.Load(), saved.Load(), first.Load())
}

// A worker that waits for messages while the user stops serve.
func TestGateStopWithOpenRequest(t *testing.T) {
	for name, hold := range map[string]func(context.Context, *servetest.Instance, *sync.WaitGroup) error{
		"none": func(context.Context, *servetest.Instance, *sync.WaitGroup) error { return nil },
		"sqs-long-poll": holdSQSReceive, "kubectl-watch": holdWatch, "stalled-upload": holdTrickledUpload,
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			inst := servetest.Start(t, servetest.WithLeg(servetest.LegOther), servetest.WithProviders(servetest.AWS, servetest.K8s), servetest.WithPersist("on-shutdown"))
			ctx, cancel := context.WithCancel(context.Background())
			var wg sync.WaitGroup
			defer wg.Wait()
			defer cancel()
			if _, err := awsS3(inst).CreateBucket(ctx, &s3.CreateBucketInput{Bucket: aws.String("keep-me")}); err != nil {
				t.Fatal(err)
			}
			if err := hold(ctx, inst, &wg); err != nil {
				t.Fatal(err)
			}
			time.Sleep(500 * time.Millisecond)
			at := time.Now()
			exit := inst.Stop(servetest.StopGraceful)
			took := time.Since(at)
			_, serr := os.Stat(inst.StateFile)
			cancel()
			inst.Restart2(t)
			_, err := awsS3(inst).HeadBucket(context.Background(), &s3.HeadBucketInput{Bucket: aws.String("keep-me")})
			t.Logf("GATE stop %s: exit=%d after %s, state file: %v, bucket after restart: %v\nlog: %s", name, exit.Code, took.Round(time.Millisecond), serr, err, exit.Output)
			if err != nil {
				t.Errorf("%s: the bucket is lost after a graceful stop", name)
			}
		})
	}
}

// Work a request started and that ends after it.
func TestGateBackgroundWorkIsSaved(t *testing.T) {
	for _, touch := range []bool{true, false} {
		t.Run(fmt.Sprintf("touch=%v", touch), func(t *testing.T) {
			var got atomic.Int64
			sink := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				got.Add(1)
				time.Sleep(2 * time.Second)
				w.WriteHeader(http.StatusNoContent)
			}))
			defer sink.Close()
			ctx := context.Background()
			inst := servetest.Start(t, servetest.WithLeg(servetest.LegOther), servetest.WithProviders(servetest.GCP), servetest.WithPersist("on-request"))
			base := inst.URL[servetest.GCP] + "/v1/projects/cloudemu-local/"
			do := func(m, p, b string) string {
				code, body, err := gateHTTP(ctx, m, base+p, b)
				if err != nil || code != 200 {
					t.Fatalf("%s %s: %d %s %v", m, p, code, body, err)
				}
				return body
			}
			do("PUT", "topics/topicgate", `{}`)
			do("PUT", "subscriptions/subgate", `{"topic":"projects/cloudemu-local/topics/topicgate","ackDeadlineSeconds":30,"pushConfig":{"pushEndpoint":"`+sink.URL+`"}}`)
			do("POST", "topics/topicgate:publish", `{"messages":[{"data":"aGk="}]}`)
			time.Sleep(8 * time.Second) // delivered after 2 s, then 6 s of rest
			before := got.Load()
			if touch {
				do("GET", "topics/topicgate", "")
				time.Sleep(3 * time.Second)
			}
			live, _ := inst.Admin().Export(ctx)
			inst.Stop(servetest.StopCrash)
			inst.Restart2(t)
			rest, _ := inst.Admin().Export(ctx)
			for i := 0; i < len(live) && i < len(rest); i++ {
				if live[i] != rest[i] {
					t.Logf("GATE live %.900s\nGATE rest %.900s", live[max(0, i-300):], rest[max(0, i-300):])
					break
				}
			}
			do("POST", "topics/topicgate:publish", `{"messages":[{"data":"aGk="}]}`)
			time.Sleep(35 * time.Second)
			before++ // the new one
			t.Logf("GATE push touch=%v: deliveries before kill %d, after restart %d; export size live %d restored %d", touch, before, got.Load()-before, len(live), len(rest))
			if got.Load() != before {
				t.Errorf("a message acknowledged 6 s before the kill came again")
			}
		})
	}
}

var _ = sqs.New

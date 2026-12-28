package aws_test

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2/providers/aws"
	dbdriver "github.com/stackshy/cloudemu/v2/services/database/driver"
	serverlessdriver "github.com/stackshy/cloudemu/v2/services/serverless/driver"
	sfndriver "github.com/stackshy/cloudemu/v2/services/sfn/driver"
)

// orders streams to a function that writes "seen" to the table audit.
func probeStream(t *testing.T) *aws.Provider {
	t.Helper()
	ctx := context.Background()
	p := aws.New()

	if err := p.DynamoDB.CreateTable(ctx, dbdriver.TableConfig{
		Name: "orders", PartitionKey: "pk", StreamEnabled: true, StreamViewType: "NEW_AND_OLD_IMAGES",
	}); err != nil {
		t.Fatal(err)
	}
	if err := p.DynamoDB.CreateTable(ctx, dbdriver.TableConfig{Name: "audit", PartitionKey: "pk"}); err != nil {
		t.Fatal(err)
	}
	cfg, err := p.DynamoDB.DescribeTable(ctx, "orders")
	if err != nil {
		t.Fatal(err)
	}
	p.Lambda.RegisterHandler("onorder", func(ctx context.Context, _ []byte) ([]byte, error) {
		return nil, p.DynamoDB.PutItem(ctx, "audit", map[string]any{"pk": "seen"})
	})
	if _, err = p.Lambda.CreateFunction(ctx, serverlessdriver.FunctionConfig{Name: "onorder", Runtime: "go1.x", Handler: "main"}); err != nil {
		t.Fatal(err)
	}
	if _, err = p.Lambda.CreateEventSourceMapping(ctx, serverlessdriver.EventSourceMappingConfig{
		EventSourceArn: cfg.StreamArn, FunctionName: "onorder", Enabled: true,
	}); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestProbeSFNStreamEffect(t *testing.T) {
	const def = `{"StartAt":"Put","States":{
	"Put":{"Type":"Task","Resource":"arn:aws:states:::dynamodb:putItem","Parameters":{"TableName":"orders","Item":{"pk":{"S":"o1"}}},"Next":"W"},
	"W":{"Type":"Wait","Seconds":60,"Next":"Get"},
	"Get":{"Type":"Task","Resource":"arn:aws:states:::dynamodb:getItem","Parameters":{"TableName":"audit","Key":{"pk":{"S":"seen"}}},"End":true}}}`

	for _, typ := range []string{"EXPRESS", "STANDARD"} {
		t.Run(typ, func(t *testing.T) {
			ctx := context.Background()
			p := probeStream(t)
			arn, _, _, err := p.SFN.CreateStateMachine(ctx, sfndriver.CreateStateMachineInput{
				Name: "sm", Type: typ, Definition: def, RoleArn: "arn:aws:iam::123456789012:role/sfn",
			})
			if err != nil {
				t.Fatal(err)
			}
			start := p.SFN.StartExecution
			if typ == "EXPRESS" {
				start = p.SFN.StartSyncExecution
			}
			ex, err := start(ctx, sfndriver.StartExecutionInput{StateMachineArn: arn, Input: "{}"})
			if err != nil {
				t.Fatal(err)
			}
			if typ == "STANDARD" {
				time.Sleep(300 * time.Millisecond)
				if ex, err = p.SFN.DescribeExecution(ctx, ex.ARN); err != nil {
					t.Fatal(err)
				}
			}
			t.Logf("status %s output %s", ex.Status, ex.Output)
			if !strings.Contains(ex.Output, "seen") {
				t.Errorf("60 s after putItem the stream Lambda has not run: %s", ex.Output)
			}
		})
	}
}

func TestProbeLambdaHandlerStreamEffect(t *testing.T) {
	ctx := context.Background()
	p := probeStream(t)
	var found bool
	p.Lambda.RegisterHandler("api", func(ctx context.Context, _ []byte) ([]byte, error) {
		if err := p.DynamoDB.PutItem(ctx, "orders", map[string]any{"pk": "o2"}); err != nil {
			return nil, err
		}
		it, err := p.DynamoDB.GetItem(ctx, "audit", map[string]any{"pk": "seen"})
		found = err == nil && it != nil
		return nil, nil
	})
	if _, err := p.Lambda.CreateFunction(ctx, serverlessdriver.FunctionConfig{Name: "api", Runtime: "go1.x", Handler: "main"}); err != nil {
		t.Fatal(err)
	}
	if _, err := p.Lambda.Invoke(ctx, serverlessdriver.InvokeInput{FunctionName: "api", Payload: []byte("{}")}); err != nil {
		t.Fatal(err)
	}
	if !found {
		t.Error("a handler that polls for the stream effect with its own ctx never sees it")
	}
}

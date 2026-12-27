package sns

import (
	"context"
	"sync"
	"time"

	"github.com/stackshy/cloudemu/v2/config"
)

func mutantClock() time.Time  { return config.NewOptions().Clock.Now() }
func controlClock() time.Time { return time.Now() }

func mutantGoroutine(done context.Context, work func()) { context.AfterFunc(done, work) }
func controlGoroutine(work func())                      { go work() }

func (m *Mock) mutantLockStore(ctx context.Context, arn string) {
	m.topics.Update(arn, func(d *topicData) *topicData {
		_ = m.monitoring.PutMetricData(ctx, nil)

		return d
	})
}

func (m *Mock) mutantLockLocalInterface(ctx context.Context, mu *sync.Mutex, arn string) {
	mu.Lock()
	defer mu.Unlock()

	_ = m.sqs.DeliverExternal(ctx, arn, "x")
}

func (m *Mock) controlLock(ctx context.Context, mu *sync.Mutex) {
	mu.Lock()
	defer mu.Unlock()

	_ = m.monitoring.PutMetricData(ctx, nil)
}

var (
	_ = mutantClock
	_ = controlClock
	_ = mutantGoroutine
	_ = controlGoroutine
	_ = (*Mock).mutantLockStore
	_ = (*Mock).mutantLockLocalInterface
	_ = (*Mock).controlLock
)

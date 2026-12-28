package kinesis

import (
	"context"
	"io"
	"sync"
	"time"

	"github.com/stackshy/cloudemu/v2/services/kinesis/driver"
)

const (
	// subscriptionLifetime is how long one subscription stays open: Kinesis
	// pushes events "for up to 5 minutes, after which time you need to call
	// SubscribeToShard again to renew the subscription".
	subscriptionLifetime = 5 * time.Minute
	// subscriptionPoll is how often an open subscription looks for new records.
	subscriptionPoll = 200 * time.Millisecond
	// subscribeCooldown is how long a fresh SubscribeToShard for the same consumer
	// and shard is rejected after a successful one (SubscribeToShard API reference:
	// "within 5 seconds of a successful call, you'll get a ResourceInUseException").
	subscribeCooldown = 5 * time.Second
)

// signal is something that happens once.
type signal struct {
	once sync.Once
	ch   chan struct{}
}

func newSignal() *signal { return &signal{ch: make(chan struct{})} }

func (s *signal) send() { s.once.Do(func() { close(s.ch) }) }

// subscription is one opened SubscribeToShard. It has no goroutine: the reader
// polls the shard inside Next.
type subscription struct {
	m                    *Mock
	consumerARN, shardID string
	openedAt             time.Time
	closed               *signal // by the reader
	takenOver            *signal // by a later SubscribeToShard of the consumer

	last *driver.SubscribeToShardResult // the last event; the reader's alone
}

var _ driver.ShardSubscription = (*subscription)(nil)

// Close ends every open subscription: the streams they read are replaced or
// shut down.
func (m *Mock) Close() error {
	m.closed.send()

	return nil
}

func (s *subscription) Close() { s.closed.send() }

// Next implements driver.ShardSubscription. The lifetime and the heartbeat
// follow the provider clock; the poll is wall-clock time, since a fake clock's
// After fires at once.
func (s *subscription) Next(ctx context.Context) (*driver.SubscribeToShardResult, error) {
	if s.last.ContinuationSequenceNumber == "" {
		return nil, io.EOF
	}

	tick := time.NewTicker(subscriptionPoll)
	defer tick.Stop()

	for {
		if err := s.wait(ctx, tick.C); err != nil {
			return nil, err
		}

		res, err := s.m.SubscribeToShard(ctx, driver.SubscribeToShardInput{
			ConsumerARN:            s.consumerARN,
			ShardID:                s.shardID,
			StartingPositionType:   driver.IteratorAfterSequenceNumber,
			StartingSequenceNumber: s.last.ContinuationSequenceNumber,
			Renewal:                true,
			LastEventAt:            s.last.At,
		})
		if err != nil {
			return nil, err
		}

		if !res.Idle {
			s.last = res

			return res, nil
		}
	}
}

// wait returns nil at the next tick, and an error when the subscription ended.
func (s *subscription) wait(ctx context.Context, tick <-chan time.Time) error {
	select {
	case <-ctx.Done():
		return io.EOF
	case <-s.closed.ch:
		return io.EOF
	case <-s.m.closed.ch:
		return io.EOF
	case <-s.takenOver.ch:
		return errInUse("a later SubscribeToShard call of consumer %s took over the subscription to shard %s", s.consumerARN, s.shardID)
	case <-tick:
	}

	if s.m.now().Sub(s.openedAt) >= subscriptionLifetime {
		return io.EOF
	}

	return nil
}

// openSubscription enforces the 5-second rule and records a new subscription
// of the consumer to the shard. The one it replaces, if any, is taken over once
// the edit of sd is stored.
func (m *Mock) openSubscription(sd *streamData, consumerARN, shardID string) (opened, replaced *subscription, err error) {
	key := consumerARN + "|" + shardID
	now := m.now()

	last, ok := sd.lastSubscribe[key]
	if ok && now.Sub(last.openedAt) < subscribeCooldown {
		return nil, nil, errInUse("consumer %s already has a subscription to shard %s opened within the last %s",
			consumerARN, shardID, subscribeCooldown)
	}

	s := &subscription{
		m: m, consumerARN: consumerARN, shardID: shardID, openedAt: now, closed: newSignal(), takenOver: newSignal(),
	}

	subs := map[string]*subscription{key: s}
	for k, v := range sd.lastSubscribe {
		if k != key {
			subs[k] = v
		}
	}

	sd.lastSubscribe = subs

	return s, last, nil
}

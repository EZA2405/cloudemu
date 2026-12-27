package memstore

import "sync/atomic"

// Counter counts the committed changes of the stores and cells of one service.
// Equal counts of one Counter mean that nothing changed in between.
type Counter struct{ n atomic.Uint64 }

// NewCounter returns a Counter at zero.
func NewCounter() *Counter { return &Counter{} }

// Load returns the count.
func (c *Counter) Load() uint64 { return c.n.Load() }

// add counts one change. The store or cell calls it under its write lock, so
// who reads the new count also reads the change. A nil Counter counts nothing.
func (c *Counter) add() {
	if c != nil {
		c.n.Add(1)
	}
}

// Option configures a Store or a Cell.
type Option func(*options)

type options struct{ counter *Counter }

// WithCounter makes every committed write of the store or cell add one to c. A
// failed Mutate, and a delete of a key that is not there, write nothing.
func WithCounter(c *Counter) Option { return func(o *options) { o.counter = c } }

func optionsOf(opts []Option) options {
	var o options
	for _, opt := range opts {
		opt(&o)
	}

	return o
}

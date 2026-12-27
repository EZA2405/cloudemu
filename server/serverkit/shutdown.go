package serverkit

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"sync"
	"time"

	"github.com/stackshy/cloudemu/v2/internal/lifecycle"
	"github.com/stackshy/cloudemu/v2/internal/snapshot"
	"github.com/stackshy/cloudemu/v2/server/wire"
)

// A stop has two parts with a time limit of their own: open requests may end,
// then the state is saved. Together they fit into --shutdown-timeout.
const (
	// finalSaveReserve is the end of --shutdown-timeout that open requests do
	// not get when a final save follows, at most half of it. With the default
	// of 10 s the save begins after 6 s at the latest, so it is done before
	// docker stop kills the process after its own 10 s.
	finalSaveReserve = 4 * time.Second
	// finalSaveWait is how long the final save waits for writers that do not
	// come to rest. It begins after the requests ended, however long they took.
	// Once the state is captured nothing cuts the write off.
	finalSaveWait = 3 * time.Second
	// uploadIdleLimit is how long an upload may send nothing during a stop.
	uploadIdleLimit = 2 * time.Second
)

// drainTimeout is how long open requests may go on during a stop.
func (a *App) drainTimeout() time.Duration {
	limit := a.shutdownTimeout()
	if a.flusher == nil || a.flusher.strategy == StrategyManual {
		return limit
	}

	return limit - min(finalSaveReserve, limit/2) //nolint:mnd // half of it
}

// drain stops all listeners at the same time and waits for their open requests
// until drainTimeout. What is open then is cut off and is an error.
func (a *App) drain(servers []listenerServer) error {
	limit := a.drainTimeout()

	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()

	done := make(chan error, len(servers))
	group := lifecycle.NewGroup()

	for _, s := range servers {
		group.Start(func(context.Context) {
			err := s.shutdown(ctx)
			if errors.Is(err, context.DeadlineExceeded) {
				err = fmt.Errorf("%s: requests still open after %s were cut off: %w", s.name(), limit, err)
			}

			done <- err
		})
	}

	errs := make([]error, len(servers))
	for i := range errs {
		errs[i] = <-done
	}

	return errors.Join(errs...)
}

// finalSave stops the flusher, which saves the state for the last time.
func (a *App) finalSave() error {
	ctx, cancel := context.WithTimeout(context.Background(), finalSaveWait)
	defer cancel()

	return a.flusher.Stop(ctx)
}

// scopeBody parks the write scope while the handler waits for request bytes.
// Once the server shuts down, a wait longer than uploadIdleLimit fails, so a
// stalled upload does not hold up the stop.
type scopeBody struct {
	io.ReadCloser

	ctx         context.Context
	setDeadline func(time.Time) error

	mu      sync.Mutex
	waiting bool
	armed   bool
}

// newScopeBody wraps the body of r, whose context is ctx. release must run
// before the handler returns.
func newScopeBody(ctx context.Context, w http.ResponseWriter, r *http.Request) (body *scopeBody, release func()) {
	body = &scopeBody{ReadCloser: r.Body, ctx: ctx, setDeadline: http.NewResponseController(w).SetReadDeadline}
	stop := context.AfterFunc(wire.Shutdown(ctx), body.shutdown)

	return body, func() { stop() }
}

func (b *scopeBody) Read(p []byte) (int, error) {
	resume := snapshot.Park(b.ctx)
	defer resume()

	b.begin()

	n, err := b.ReadCloser.Read(p)
	b.end(err)

	return n, err
}

func (b *scopeBody) begin() {
	b.mu.Lock()
	defer b.mu.Unlock()

	b.waiting = true
	if wire.Shutdown(b.ctx).Err() != nil {
		b.arm()
	}
}

// end takes the limit back after bytes came. After a failure it stays, so what
// net/http still reads of the body fails at once too.
func (b *scopeBody) end(err error) {
	b.mu.Lock()
	defer b.mu.Unlock()

	b.waiting = false
	if b.armed && (err == nil || errors.Is(err, io.EOF)) {
		b.armed = false
		_ = b.setDeadline(time.Time{})
	}
}

// shutdown limits the wait that is running when the server shuts down.
func (b *scopeBody) shutdown() {
	b.mu.Lock()
	defer b.mu.Unlock()

	if b.waiting {
		b.arm()
	}
}

// arm limits the wait. A writer that has no deadlines leaves the upload to the
// end of the drain.
func (b *scopeBody) arm() {
	b.armed = true
	_ = b.setDeadline(time.Now().Add(uploadIdleLimit))
}

package operations

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/stackshy/cloudemu/v2/internal/snapshot"
	opdriver "github.com/stackshy/cloudemu/v2/services/operations/driver"
)

var _ snapshot.Snapshottable = (*Mock)(nil)

// registrySnapshot is the saved state: the records in creation order, and the
// last sequence number handed out, which may belong to a deleted record.
type registrySnapshot struct {
	Operations []savedOperation `json:"operations,omitempty"`
	Seq        uint64           `json:"seq,omitempty"`
}

// savedOperation is a record without the start and end times that equal its
// creation time. The registry can hold tens of thousands of records, and the
// work of a recorded call is done when it is created, so they mostly do.
type savedOperation struct {
	opdriver.Operation
	Started time.Time `json:"started,omitzero"`
	Ended   time.Time `json:"ended,omitzero"`
}

//nolint:gocritic // the store keeps values
func save(op opdriver.Operation) savedOperation {
	out := savedOperation{Operation: op}

	if !op.Started.Equal(op.Created) {
		out.Started = op.Started
	}

	if !op.Ended.Equal(op.Created) {
		out.Ended = op.Ended
	}

	return out
}

func (s *savedOperation) load() opdriver.Operation {
	op := s.Operation
	op.Started, op.Ended = s.Started, s.Ended

	if op.Started.IsZero() {
		op.Started = op.Created
	}

	if op.Ended.IsZero() {
		op.Ended = op.Created
	}

	return op
}

// Snapshot captures every record.
func (m *Mock) Snapshot(context.Context, snapshot.Options) (snapshot.Frozen, error) {
	m.mu.RLock()
	ops, seq := m.under(func(string) bool { return true }), m.seq
	m.mu.RUnlock()

	snap := registrySnapshot{Operations: make([]savedOperation, len(ops)), Seq: seq}
	for i := range ops {
		snap.Operations[i] = save(ops[i])
	}

	return snapshot.Encoded(snap)
}

// Restore loads the records in their saved order. A registry with lower caps
// than the saved one keeps the newest records.
func (m *Mock) Restore(_ context.Context, seg snapshot.Segment) error {
	var snap registrySnapshot
	if err := json.Unmarshal(seg.State, &snap); err != nil {
		return fmt.Errorf("operations: parse snapshot: %w", err)
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	m.records.Clear()
	clear(m.parents)

	for i := range snap.Operations {
		m.add(snap.Operations[i].load())
	}

	m.seq = snap.Seq

	return nil
}

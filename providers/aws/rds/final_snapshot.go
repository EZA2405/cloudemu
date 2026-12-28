package rds

import (
	"context"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	rdsdriver "github.com/stackshy/cloudemu/v2/services/relationaldb/driver"
)

var (
	_ rdsdriver.FinalSnapshotInstances = (*Mock)(nil)
	_ rdsdriver.FinalSnapshotClusters  = (*Mock)(nil)
)

const (
	reasonParameterCombination = "InvalidParameterCombination"
	msgFinalSnapshotID         = "FinalDBSnapshotIdentifier is required unless SkipFinalSnapshot is true"
)

func errProtectedInstance() error {
	return cerrors.NewReason(cerrors.InvalidArgument, reasonParameterCombination,
		"Cannot delete protected DB Instance, please disable deletion protection and try again.")
}

func errProtectedCluster() error {
	return cerrors.NewReason(cerrors.InvalidArgument, reasonParameterCombination,
		"Cannot delete protected DB Cluster, please disable deletion protection and try again.")
}

// DeleteInstanceWithSnapshot takes the final snapshot of a standalone instance
// and deletes it. A cluster member has none: DeleteClusterWithSnapshot takes
// the snapshot of the cluster.
func (m *Mock) DeleteInstanceWithSnapshot(ctx context.Context, id string, final rdsdriver.FinalSnapshot) error {
	inst, ok := m.instances.Get(id)

	switch {
	case !ok:
		return cerrors.Newf(cerrors.NotFound, "DB instance %q not found", id)
	case inst.DeletionProtection:
		return errProtectedInstance()
	case inst.ClusterID != "" || final.Skip:
		return m.DeleteInstance(ctx, id)
	case final.ID == "":
		return cerrors.NewReason(cerrors.InvalidArgument, reasonParameterCombination, msgFinalSnapshotID)
	}

	if _, err := m.CreateSnapshot(ctx, rdsdriver.SnapshotConfig{ID: final.ID, InstanceID: id}); err != nil {
		return err
	}

	// Live read replicas or a change since the check can still refuse the
	// delete. The snapshot goes with it, as RDS checks before it takes one.
	if err := m.DeleteInstance(ctx, id); err != nil {
		_ = m.DeleteSnapshot(ctx, final.ID)

		return err
	}

	return nil
}

// DeleteClusterWithSnapshot takes the final snapshot of a cluster and deletes
// it.
func (m *Mock) DeleteClusterWithSnapshot(ctx context.Context, id string, final rdsdriver.FinalSnapshot) error {
	cluster, ok := m.clusters.Get(id)

	switch {
	case !ok:
		return cerrors.Newf(cerrors.NotFound, "DB cluster %q not found", id)
	case cluster.DeletionProtection:
		return errProtectedCluster()
	case final.Skip:
		return m.DeleteCluster(ctx, id)
	case final.ID == "":
		return cerrors.NewReason(cerrors.InvalidArgument, reasonParameterCombination, msgFinalSnapshotID)
	}

	if _, err := m.CreateClusterSnapshot(ctx, rdsdriver.ClusterSnapshotConfig{ID: final.ID, ClusterID: id}); err != nil {
		return err
	}

	if err := m.DeleteCluster(ctx, id); err != nil {
		_ = m.DeleteClusterSnapshot(ctx, final.ID)

		return err
	}

	return nil
}

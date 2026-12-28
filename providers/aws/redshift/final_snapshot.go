package redshift

import (
	"context"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	rdbdriver "github.com/stackshy/cloudemu/v2/services/relationaldb/driver"
)

var _ rdbdriver.FinalSnapshotClusters = (*Mock)(nil)

// DeleteClusterWithSnapshot takes the final snapshot of a cluster and deletes
// it. A refused delete leaves no snapshot.
func (m *Mock) DeleteClusterWithSnapshot(ctx context.Context, id string, final rdbdriver.FinalSnapshot) error {
	switch {
	case !m.clusters.Has(id):
		return cerrors.Newf(cerrors.NotFound, "Redshift cluster %q not found", id)
	case final.Skip:
		return m.DeleteCluster(ctx, id)
	case final.ID == "":
		return cerrors.NewReason(cerrors.InvalidArgument, "InvalidParameterCombination",
			"FinalClusterSnapshotIdentifier is required unless SkipFinalClusterSnapshot is true")
	}

	if _, err := m.CreateClusterSnapshot(ctx, rdbdriver.ClusterSnapshotConfig{ID: final.ID, ClusterID: id}); err != nil {
		return err
	}

	if err := m.DeleteCluster(ctx, id); err != nil {
		_ = m.DeleteClusterSnapshot(ctx, final.ID)

		return err
	}

	return nil
}

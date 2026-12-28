package compute

import (
	"cmp"
	"context"
	"slices"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/internal/ocierr"
	"github.com/stackshy/cloudemu/v2/services/compute/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

var _ driver.OCICompute = (*Mock)(nil)

// Sort keys and orders of an instance listing.
const (
	sortByTimeCreated = "TIMECREATED"
	sortByDisplayName = "DISPLAYNAME"
	sortAsc           = "ASC"
	sortDesc          = "DESC"
)

// LaunchOCIInstance launches one instance and records its OCI-only attributes.
//
//cloudemu:operation workrequest
//nolint:gocritic // hugeParam: the driver interface fixes the signature.
func (m *Mock) LaunchOCIInstance(ctx context.Context, spec driver.OCILaunch) (*driver.Instance, error) {
	if err := m.checkLaunch(&spec); err != nil {
		return nil, err
	}

	instances, err := m.RunInstances(scope.WithCompartment(ctx, spec.CompartmentID), spec.Config, 1)
	if err != nil {
		return nil, err
	}

	if err := m.SetInstanceDetails(instances[0].ID, spec.Details); err != nil {
		return nil, err
	}

	return &instances[0], nil
}

// checkLaunch refuses what OCI refuses in a launch request.
func (m *Mock) checkLaunch(spec *driver.OCILaunch) error {
	for _, field := range []struct{ name, value string }{
		{"compartmentId", spec.CompartmentID},
		{"shape", spec.Config.InstanceType},
		{"availabilityDomain", spec.Details.AvailabilityDomain},
		{"createVnicDetails.subnetId", spec.Config.SubnetID},
	} {
		if err := ocierr.Required(field.name, field.value); err != nil {
			return err
		}
	}

	if err := m.checkShapeConfig(spec.Config.InstanceType, spec.Details.ShapeConfig); err != nil {
		return err
	}

	return ocierr.Required("imageId or sourceDetails", spec.Config.ImageID)
}

// checkShapeConfig checks a shapeConfig against the bounds of the shape. An
// unknown shape passes: the launch or update answers 404 for it.
func (m *Mock) checkShapeConfig(name string, cfg *driver.OCIShapeConfig) error {
	shape, ok := m.Shape(name)
	if cfg == nil || !ok {
		return nil
	}

	// Without a choice of OCPUs an instance has the shape's own.
	ocpus := cmp.Or(cfg.OCPUs, shape.OCPUs)

	switch {
	case !shape.IsFlexible:
		return cerrors.Newf(cerrors.InvalidArgument,
			"shapeConfig is only valid for a flexible shape; %s is fixed", shape.Name)
	case cfg.OCPUs != 0 && (cfg.OCPUs < shape.MinOCPUs || cfg.OCPUs > shape.MaxOCPUs):
		return cerrors.Newf(cerrors.InvalidArgument, "shapeConfig.ocpus %g is outside %g-%g for %s",
			cfg.OCPUs, shape.MinOCPUs, shape.MaxOCPUs, shape.Name)
	case cfg.MemoryInGBs != 0 && (cfg.MemoryInGBs < shape.MinMemoryInGBs || cfg.MemoryInGBs > shape.MaxMemoryInGBs):
		return cerrors.Newf(cerrors.InvalidArgument, "shapeConfig.memoryInGBs %g is outside %g-%g for %s",
			cfg.MemoryInGBs, shape.MinMemoryInGBs, shape.MaxMemoryInGBs, shape.Name)
	case shape.MaxMemoryPerOCPU != 0 && cfg.MemoryInGBs > ocpus*shape.MaxMemoryPerOCPU:
		return cerrors.Newf(cerrors.InvalidArgument, "shapeConfig.memoryInGBs %g exceeds %g GB per OCPU for %g OCPUs on %s",
			cfg.MemoryInGBs, shape.MaxMemoryPerOCPU, ocpus, shape.Name)
	default:
		return nil
	}
}

// GetOCIInstance implements driver.OCICompute.
func (m *Mock) GetOCIInstance(ctx context.Context, id string) (*driver.Instance, error) {
	found, err := m.DescribeInstances(ctx, []string{id}, nil)
	if err != nil {
		return nil, err
	}

	if len(found) == 0 {
		return nil, notFoundf("instance %s not found", id)
	}

	return &found[0], nil
}

// UpdateOCIInstance implements driver.OCICompute.
//
//cloudemu:operation workrequest
//nolint:gocritic // hugeParam: the driver interface fixes the signature.
func (m *Mock) UpdateOCIInstance(ctx context.Context, id string, upd driver.OCIInstanceUpdate) (*driver.Instance, error) {
	inst, err := m.GetOCIInstance(ctx, id)
	if err != nil {
		return nil, err
	}

	if err := m.checkShapeConfig(cmp.Or(upd.Shape, inst.InstanceType), upd.ShapeConfig); err != nil {
		return nil, err
	}

	if err := m.ModifyInstance(ctx, id, driver.ModifyInstanceInput{InstanceType: upd.Shape, Tags: upd.Tags}); err != nil {
		return nil, err
	}

	if err := m.updateDetails(id, &upd); err != nil {
		return nil, err
	}

	return m.GetOCIInstance(ctx, id)
}

// updateDetails folds an update into the stored details and leaves the ones it
// does not name alone.
func (m *Mock) updateDetails(id string, upd *driver.OCIInstanceUpdate) error {
	d, ok := m.InstanceDetails(id)
	if !ok {
		return notFoundf("instance %s not found", id)
	}

	d.DisplayName = cmp.Or(upd.DisplayName, d.DisplayName)
	d.FaultDomain = cmp.Or(upd.FaultDomain, d.FaultDomain)

	if upd.Metadata != nil {
		d.Metadata = upd.Metadata
	}

	if upd.ExtendedMetadata != nil {
		d.ExtendedMetadata = upd.ExtendedMetadata
	}

	if upd.ShapeConfig != nil {
		d.ShapeConfig = upd.ShapeConfig
	} else if shape, ok := m.Shape(upd.Shape); ok && !shape.IsFlexible {
		// A move to a fixed shape takes the shape's own OCPUs and memory.
		d.ShapeConfig = nil
	}

	if upd.AgentConfig != nil {
		d.AgentConfig = upd.AgentConfig
	}

	return m.SetInstanceDetails(id, d)
}

// FindOCIInstances implements driver.OCICompute.
//
//nolint:gocritic // hugeParam: the driver interface fixes the signature.
func (m *Mock) FindOCIInstances(ctx context.Context, filter driver.OCIInstanceFilter) ([]driver.Instance, error) {
	compare, err := m.instanceOrder(filter.SortBy, filter.SortOrder)
	if err != nil {
		return nil, err
	}

	found, err := m.DescribeInstances(ctx, nil, filter.Filters)
	if err != nil {
		return nil, err
	}

	wanted := scope.Scope{Compartment: filter.CompartmentID}

	found = slices.DeleteFunc(found, func(i driver.Instance) bool {
		return !m.Scope(i.ID).Matches(wanted) || filter.DisplayName != "" && m.displayName(&i) != filter.DisplayName
	})
	slices.SortStableFunc(found, func(a, b driver.Instance) int { return compare(&a, &b) })

	return found, nil
}

func (m *Mock) displayName(i *driver.Instance) string {
	d, _ := m.InstanceDetails(i.ID)

	return cmp.Or(d.DisplayName, i.Tags[driver.OCITagDisplayName])
}

// instanceOrder returns the comparison a listing is sorted by.
func (m *Mock) instanceOrder(sortBy, order string) (func(a, b *driver.Instance) int, error) {
	var compare func(a, b *driver.Instance) int

	switch sortBy {
	case "", sortByTimeCreated:
		order = cmp.Or(order, sortDesc)
		compare = func(a, b *driver.Instance) int {
			return cmp.Or(cmp.Compare(m.Created(a.ID), m.Created(b.ID)), cmp.Compare(a.ID, b.ID))
		}
	case sortByDisplayName:
		compare = func(a, b *driver.Instance) int { return cmp.Compare(m.displayName(a), m.displayName(b)) }
	default:
		return nil, cerrors.New(cerrors.InvalidArgument, "sortBy must be TIMECREATED or DISPLAYNAME")
	}

	switch order {
	case "", sortAsc:
		return compare, nil
	case sortDesc:
		return func(a, b *driver.Instance) int { return compare(b, a) }, nil
	default:
		return nil, cerrors.New(cerrors.InvalidArgument, "sortOrder must be ASC or DESC")
	}
}

// GetOCIVolume implements driver.OCICompute.
func (m *Mock) GetOCIVolume(ctx context.Context, id string) (*driver.VolumeInfo, error) {
	found, err := m.DescribeVolumes(ctx, []string{id})
	if err != nil {
		return nil, err
	}

	if len(found) == 0 {
		return nil, notFoundf("volume %s not found", id)
	}

	return &found[0], nil
}

// GetVolumeBackup implements driver.OCICompute.
func (m *Mock) GetVolumeBackup(ctx context.Context, id string, boot bool) (*driver.SnapshotInfo, error) {
	found, err := m.DescribeSnapshots(ctx, []string{id})
	if err != nil {
		return nil, err
	}

	if len(found) == 0 {
		return nil, notFoundf("volume backup %s not found", id)
	}

	if _, isBoot, _ := m.VolumeBackupDetails(id); isBoot != boot {
		collection := "volumeBackups"
		if boot {
			collection = "bootVolumeBackups"
		}

		return nil, notFoundf("backup %s is not a %s member", id, collection)
	}

	return &found[0], nil
}

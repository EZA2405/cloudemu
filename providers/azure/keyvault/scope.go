package keyvault

import (
	"context"
	"strings"

	"github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/scope"
	"github.com/stackshy/cloudemu/v2/services/secrets/driver"
)

func inResourceGroup(info *driver.KVVaultInfo, in scope.Scope) bool {
	return info.Scope.Matches(scope.Scope{Subscription: in.Subscription, ResourceGroup: in.ResourceGroup})
}

func notInResourceGroup(name string, in scope.Scope) error {
	return errors.Newf(errors.NotFound, "vault %s not found in resource group %s", name, in.ResourceGroup)
}

// checkVaultPut refuses an invalid vault name, and a name that is in use in
// another resource group: names are global and a vault never moves.
func (m *Mock) checkVaultPut(cfg *driver.KVVaultConfig) error {
	if !validVaultName(cfg.Name) {
		return errors.NewReasonf(errors.InvalidArgument, "VaultNameNotValid",
			"The vault name '%s' is invalid. The name must be 3-24 characters of letters, digits and hyphens, "+
				"start with a letter, end with a letter or digit and have no consecutive hyphens.", cfg.Name)
	}

	if existing, ok := m.armVaults.Get(cfg.Name); ok && !inResourceGroup(existing, cfg.Scope) {
		return errors.NewReasonf(errors.FailedPrecondition, "Conflict", "vault %s already exists in another resource group", cfg.Name)
	}

	return nil
}

// GetVaultInScope returns the vault when it lives in the resource group of in.
func (m *Mock) GetVaultInScope(ctx context.Context, name string, in scope.Scope) (*driver.KVVaultInfo, error) {
	info, err := m.GetVault(ctx, name)
	if err != nil {
		return nil, err
	}

	if !inResourceGroup(info, in) {
		return nil, notInResourceGroup(name, in)
	}

	return info, nil
}

// UpdateVaultInScope is UpdateVault for a vault of the resource group of in.
func (m *Mock) UpdateVaultInScope(
	ctx context.Context, name string, in scope.Scope, mutate func(*driver.KVVaultInfo) error,
) (*driver.KVVaultInfo, error) {
	return m.UpdateVault(ctx, name, func(v *driver.KVVaultInfo) error {
		if !inResourceGroup(v, in) {
			return notInResourceGroup(name, in)
		}

		return mutate(v)
	})
}

// UpdateAccessPoliciesInScope applies an accessPolicies/{kind} update to a
// vault of the resource group of in and returns the vault.
func (m *Mock) UpdateAccessPoliciesInScope(
	ctx context.Context, name string, in scope.Scope, kind string, entries []driver.KVAccessPolicy,
) (*driver.KVVaultInfo, error) {
	update := driver.KVAccessPolicyUpdateKind(strings.ToLower(kind))

	switch update {
	case driver.KVAccessPolicyAdd, driver.KVAccessPolicyReplace, driver.KVAccessPolicyRemove:
	default:
		return nil, errors.NewReasonf(errors.InvalidArgument, "BadRequest",
			"The access policy update kind '%s' is invalid. Valid values are add, replace and remove.", kind)
	}

	info, err := m.GetVault(ctx, name)
	if err != nil || !inResourceGroup(info, in) {
		return nil, notInResourceGroup(name, in)
	}

	info.Properties.AccessPolicies, err = m.UpdateVaultAccessPolicies(ctx, name, update, entries)
	if err != nil {
		return nil, err
	}

	return info, nil
}

// CheckVaultDataPlane refuses a call to a soft-deleted vault. Its DNS name no
// longer resolves on Azure; the closest HTTP answer is a 404.
//
//cloudemu:nointercept a check before every data-plane call; no Azure operation
func (m *Mock) CheckVaultDataPlane(name string) error {
	if !m.IsVaultSoftDeleted(name) {
		return nil
	}

	return errors.NewReasonf(errors.NotFound, "VaultNotFound", "The vault '%s' is deleted.", name)
}

// CheckDeletedManagedHSM finds none: Managed HSMs are not emulated.
func (*Mock) CheckDeletedManagedHSM(_ context.Context, name string) error {
	return errors.Newf(errors.NotFound, "The Resource 'Microsoft.KeyVault/deletedManagedHSMs/%s' was not found.", name)
}

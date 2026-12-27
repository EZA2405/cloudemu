package cosmosdb

import (
	"context"
	"testing"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/database/driver"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// TestCheckAccountName checks the name over all subscriptions; a container
// table is not an account.
func TestCheckAccountName(t *testing.T) {
	ctx := context.Background()
	m := newTestMock()

	for name, sub := range map[string]string{"acct1": "sub-1", "acct2": "sub-2"} {
		require.NoError(t, m.CreateTable(ctx, driver.TableConfig{Name: name}))
		m.SetTableAttributes(name, driver.AccountAttributes{Subscription: sub, ResourceGroup: "rg"})
	}

	require.NoError(t, m.CreateTable(ctx, driver.TableConfig{Name: "acct1/db1/coll1", PartitionKey: "pk"}))
	m.PurgeAccount("acct2")

	for name, want := range map[string]bool{"acct1": true, "ACCT1": true, "acct2": false, "acct": false, "acct1/db1/coll1": false} {
		err := m.CheckAccountName(ctx, name)
		assert.Equal(t, want, err == nil, name)
		assert.Equal(t, !want, cerrors.IsNotFound(err), name)
	}
}

package cosmosdb

import (
	"context"
	"testing"

	"github.com/stackshy/cloudemu/v2/services/database/driver"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// TestAccountNameExists checks the name over all subscriptions; a container
// table is not an account.
func TestAccountNameExists(t *testing.T) {
	ctx := context.Background()
	m := newTestMock()

	for name, sub := range map[string]string{"acct1": "sub-1", "acct2": "sub-2"} {
		require.NoError(t, m.CreateTable(ctx, driver.TableConfig{Name: name}))
		m.SetTableAttributes(name, driver.AccountAttributes{Subscription: sub, ResourceGroup: "rg"})
	}

	require.NoError(t, m.CreateTable(ctx, driver.TableConfig{Name: "acct1/db1/coll1", PartitionKey: "pk"}))
	m.PurgeAccount("acct2")

	for name, want := range map[string]bool{"acct1": true, "ACCT1": true, "acct2": false, "acct": false, "acct1/db1/coll1": false} {
		got, err := m.AccountNameExists(ctx, name)
		require.NoError(t, err)
		assert.Equal(t, want, got, name)
	}
}

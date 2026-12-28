package dynamodb

import (
	"cmp"
	"context"
	"regexp"
	"slices"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/internal/itemindex"
	"github.com/stackshy/cloudemu/v2/services/database/driver"
)

const (
	billingProvisioned   = "PROVISIONED"
	billingPayPerRequest = "PAY_PER_REQUEST"
	tableClassStandard   = "STANDARD"

	minTableNameLength = 3
	maxTableNameLength = 255
)

var tableNamePattern = regexp.MustCompile(`^[a-zA-Z0-9_.-]+$`)

var _ driver.TableRequester = (*Mock)(nil)

// UpdateTable checks the whole request against the table, then applies all of
// it.
func (m *Mock) UpdateTable(_ context.Context, table string, u *driver.TableUpdate) (*driver.TableConfig, error) {
	if err := checkIndexAttributes(u); err != nil {
		return nil, err
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	td, exists := m.tables[table]
	if !exists {
		return nil, cerrors.Newf(cerrors.NotFound, "table %s not found", table)
	}

	if err := checkTableUpdate(&td.config, u); err != nil {
		return nil, err
	}

	if u.BillingMode != "" || u.Throughput != nil {
		m.setThroughput(td, u)
	}

	for i := range u.Indexes {
		switch update := &u.Indexes[i]; {
		case update.Create != nil:
			m.addIndex(td, *update.Create)
		case update.Delete != "":
			m.dropIndex(td, update.Delete)
		}
	}

	if len(u.Indexes) > 0 || len(u.Attributes) > 0 {
		syncAttributeDefinitions(&td.config, u.Attributes)
	}

	if u.Stream != nil {
		m.setStream(td, *u.Stream)
	}

	if u.TableClass != "" || u.DeletionProtection != nil {
		m.setTableSettings(td, u)
	}

	cfg := td.config

	return &cfg, nil
}

// FindStream returns the table whose enabled stream has streamArn.
func (m *Mock) FindStream(_ context.Context, streamArn string) (*driver.TableConfig, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	for _, td := range m.tables {
		if td.config.StreamEnabled && td.config.StreamArn == streamArn {
			cfg := td.config

			return &cfg, nil
		}
	}

	return nil, cerrors.Newf(cerrors.NotFound, "stream %s not found", streamArn)
}

// fillTableDefaults states what DynamoDB reports for the settings a request
// left out.
func fillTableDefaults(cfg *driver.TableConfig) {
	cfg.BillingMode = cmp.Or(cfg.BillingMode, billingProvisioned)
	cfg.TableClass = cmp.Or(cfg.TableClass, tableClassStandard)

	// The caller keeps its slices.
	cfg.GSIs, cfg.LSIs = slices.Clone(cfg.GSIs), slices.Clone(cfg.LSIs)

	for i := range cfg.GSIs {
		cfg.GSIs[i].Projection = cmp.Or(cfg.GSIs[i].Projection, projectionAll)
	}

	for i := range cfg.LSIs {
		cfg.LSIs[i].Projection = cmp.Or(cfg.LSIs[i].Projection, projectionAll)
	}
}

// ValidateTable refuses what the CreateTable API refuses. The portable
// CreateTable takes a table that states less.
func (*Mock) ValidateTable(_ context.Context, req *driver.TableRequest) error {
	if err := checkTableName(req.Table.Name); err != nil {
		return err
	}

	if err := checkKeyAttributes(req.KeyAttributes, req.Table.Attributes); err != nil {
		return err
	}

	mode := cmp.Or(req.Table.BillingMode, billingProvisioned)

	if err := checkThroughput(mode, driver.Throughput{Read: req.Table.ReadCapacityUnits, Write: req.Table.WriteCapacityUnits}); err != nil {
		return err
	}

	for _, units := range req.IndexThroughput {
		if err := checkThroughput(mode, units); err != nil {
			return err
		}
	}

	return nil
}

func checkTableName(name string) error {
	switch {
	case len(name) < minTableNameLength:
		return cerrors.Newf(cerrors.InvalidArgument,
			"1 validation error detected: Value '%s' at 'tableName' failed to satisfy constraint: "+
				"Member must have length greater than or equal to %d", name, minTableNameLength)
	case len(name) > maxTableNameLength:
		return cerrors.Newf(cerrors.InvalidArgument,
			"1 validation error detected: Value '%s' at 'tableName' failed to satisfy constraint: "+
				"Member must have length less than or equal to %d", name, maxTableNameLength)
	case !tableNamePattern.MatchString(name):
		return cerrors.Newf(cerrors.InvalidArgument,
			"1 validation error detected: Value '%s' at 'tableName' failed to satisfy constraint: "+
				"Member must satisfy regular expression pattern: [a-zA-Z0-9_.-]+", name)
	}

	return nil
}

// checkKeyAttributes makes the attribute definitions and the attributes of the
// key schemas the same set.
func checkKeyAttributes(keys []string, defs []driver.AttributeDef) error {
	for _, key := range keys {
		if key != "" && !defines(defs, key) {
			return errKeyNotDefined(key)
		}
	}

	for _, def := range defs {
		if !slices.Contains(keys, def.Name) {
			return cerrors.New(cerrors.InvalidArgument,
				"One or more parameter values were invalid: "+
					"Number of attributes in KeySchema does not exactly match number of attributes defined in AttributeDefinitions")
		}
	}

	return nil
}

// checkIndexAttributes makes an update define the keys of its new indexes.
func checkIndexAttributes(u *driver.TableUpdate) error {
	for i := range u.Indexes {
		index := u.Indexes[i].Create
		if index == nil {
			continue
		}

		for _, key := range []string{index.PartitionKey, index.SortKey} {
			if key != "" && !defines(u.Attributes, key) {
				return errKeyNotDefined(key)
			}
		}
	}

	return nil
}

func defines(defs []driver.AttributeDef, name string) bool {
	return slices.ContainsFunc(defs, func(d driver.AttributeDef) bool { return d.Name == name })
}

func errKeyNotDefined(key string) error {
	return cerrors.Newf(cerrors.InvalidArgument,
		"One or more parameter values were invalid: "+
			"Some index key attributes are not defined in AttributeDefinitions. Missing attributes: %s", key)
}

// checkTableUpdate checks the update against the table as it stands.
func checkTableUpdate(cfg *driver.TableConfig, u *driver.TableUpdate) error {
	mode := cmp.Or(u.BillingMode, cfg.BillingMode)

	for i := range u.Indexes {
		if u.Indexes[i].Create == nil {
			continue
		}

		if err := checkThroughput(mode, u.Indexes[i].Throughput); err != nil {
			return err
		}
	}

	if u.BillingMode != "" || u.Throughput != nil {
		units := driver.Throughput{}
		if u.Throughput != nil {
			units = *u.Throughput
		}

		// The old capacity must not hide units sent with a switch to on demand.
		if mode != billingPayPerRequest {
			units.Read = cmp.Or(units.Read, cfg.ReadCapacityUnits)
			units.Write = cmp.Or(units.Write, cfg.WriteCapacityUnits)
		}

		if err := checkThroughput(mode, units); err != nil {
			return err
		}
	}

	return checkIndexNames(cfg, u.Indexes)
}

// checkIndexNames follows the index names through the updates in order.
func checkIndexNames(cfg *driver.TableConfig, updates []driver.IndexUpdate) error {
	names := make(map[string]bool, len(cfg.GSIs))
	for i := range cfg.GSIs {
		names[cfg.GSIs[i].Name] = true
	}

	for i := range updates {
		switch update := &updates[i]; {
		case update.Create != nil:
			if err := checkNewIndex(update.Create.Name, names[update.Create.Name]); err != nil {
				return err
			}

			names[update.Create.Name] = true
		case update.Delete != "":
			if !names[update.Delete] {
				return errNoIndex(update.Delete)
			}

			delete(names, update.Delete)
		}
	}

	return nil
}

func checkNewIndex(name string, taken bool) error {
	if name == "" {
		return cerrors.New(cerrors.InvalidArgument, "index name must not be empty")
	}

	if taken {
		return cerrors.Newf(cerrors.AlreadyExists, "index %s already exists", name)
	}

	return nil
}

func errNoIndex(name string) error {
	return cerrors.Newf(cerrors.NotFound, "index %s not found", name)
}

// checkThroughput asks for both units of a provisioned table or index and for
// none on demand.
func checkThroughput(mode string, units driver.Throughput) error {
	switch {
	case mode == billingPayPerRequest && units == driver.Throughput{}:
		return nil
	case mode == billingPayPerRequest:
		return cerrors.New(cerrors.InvalidArgument,
			"One or more parameter values were invalid: "+
				"Neither ReadCapacityUnits nor WriteCapacityUnits can be specified when BillingMode is PAY_PER_REQUEST")
	case units == driver.Throughput{}:
		return cerrors.New(cerrors.InvalidArgument,
			"One or more parameter values were invalid: "+
				"ProvisionedThroughput must be specified when BillingMode is not PAY_PER_REQUEST")
	case units.Read < 1:
		return errCapacity(units.Read, "read")
	case units.Write < 1:
		return errCapacity(units.Write, "write")
	}

	return nil
}

func errCapacity(units int64, kind string) error {
	return cerrors.Newf(cerrors.InvalidArgument,
		"1 validation error detected: Value '%d' at 'provisionedThroughput.%sCapacityUnits' "+
			"failed to satisfy constraint: Member must have value greater than or equal to 1", units, kind)
}

// The callers of the functions below hold mu.

func (m *Mock) setThroughput(td *tableData, u *driver.TableUpdate) {
	td.config.BillingMode = cmp.Or(u.BillingMode, td.config.BillingMode)

	if u.Throughput != nil {
		td.config.ReadCapacityUnits = cmp.Or(u.Throughput.Read, td.config.ReadCapacityUnits)
		td.config.WriteCapacityUnits = cmp.Or(u.Throughput.Write, td.config.WriteCapacityUnits)
	}

	m.beginUpdate(td.config.Name)
}

func (m *Mock) setTableSettings(td *tableData, u *driver.TableUpdate) {
	td.config.TableClass = cmp.Or(u.TableClass, td.config.TableClass)

	if u.DeletionProtection != nil {
		td.config.DeletionProtectionEnabled = *u.DeletionProtection
	}

	m.beginUpdate(td.config.Name)
}

func (m *Mock) beginUpdate(table string) {
	m.tableSettle.Begin(table, statusUpdating, m.opts.Clock.Now(), m.opts.SettleDuration(settleTableUpdate))
}

// addIndex and dropIndex build a new list: a described table shares the old one.
func (m *Mock) addIndex(td *tableData, cfg driver.GSIConfig) {
	cfg.Projection = cmp.Or(cfg.Projection, projectionAll)
	td.config.GSIs = append(slices.Clone(td.config.GSIs), cfg)
	itemindex.Add(td.items, itemindex.Global(&td.config, &cfg))
	m.gsiSettle.Begin(gsiSettleKey(td.config.Name, cfg.Name), statusCreating, m.opts.Clock.Now(), m.opts.SettleDuration(settleGSICreate))
}

func (m *Mock) dropIndex(td *tableData, name string) {
	td.config.GSIs = slices.DeleteFunc(slices.Clone(td.config.GSIs), func(g driver.GSIConfig) bool { return g.Name == name })
	td.items.DropView(name)
	m.gsiSettle.Clear(gsiSettleKey(td.config.Name, name))
}

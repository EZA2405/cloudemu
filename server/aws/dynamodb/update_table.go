package dynamodb

import (
	"context"
	"net/http"

	"github.com/stackshy/cloudemu/v2/server/wire"
	dbdriver "github.com/stackshy/cloudemu/v2/services/database/driver"
)

// pitrController is the optional provider capability backing
// UpdateContinuousBackups / DescribeContinuousBackups.
type pitrController interface {
	SetPITR(ctx context.Context, table string, enabled bool) error
	GetPITR(ctx context.Context, table string) (bool, error)
}

// updateTable handles UpdateTable: billing/throughput changes, GSI create/delete
// updates and stream enable/disable. It returns the refreshed TableDescription,
// matching real DynamoDB. Without it the SDK sees UnknownOperationException and
// every throughput/GSI/stream mutation fails.
func (h *Handler) updateTable(w http.ResponseWriter, r *http.Request) {
	var req struct {
		TableName             string        `json:"TableName"`
		BillingMode           string        `json:"BillingMode"`
		AttributeDefinitions  []attrDefJSON `json:"AttributeDefinitions"`
		ProvisionedThroughput *struct {
			ReadCapacityUnits  int64 `json:"ReadCapacityUnits"`
			WriteCapacityUnits int64 `json:"WriteCapacityUnits"`
		} `json:"ProvisionedThroughput"`
		GlobalSecondaryIndexUpdates []gsiUpdateJSON `json:"GlobalSecondaryIndexUpdates"`
		StreamSpecification         *struct {
			StreamEnabled  bool   `json:"StreamEnabled"`
			StreamViewType string `json:"StreamViewType"`
		} `json:"StreamSpecification"`
		TableClass                string `json:"TableClass"`
		DeletionProtectionEnabled *bool  `json:"DeletionProtectionEnabled"`
	}

	if !wire.DecodeJSON(w, r, &req) {
		return
	}

	update := &dbdriver.TableUpdate{
		BillingMode: req.BillingMode, Indexes: indexUpdates(req.GlobalSecondaryIndexUpdates),
		TableClass: req.TableClass, DeletionProtection: req.DeletionProtectionEnabled,
	}

	for _, d := range req.AttributeDefinitions {
		update.Attributes = append(update.Attributes, dbdriver.AttributeDef{Name: d.AttributeName, Type: d.AttributeType})
	}

	if pt := req.ProvisionedThroughput; pt != nil {
		update.Throughput = &dbdriver.Throughput{Read: pt.ReadCapacityUnits, Write: pt.WriteCapacityUnits}
	}

	if st := req.StreamSpecification; st != nil {
		update.Stream = &dbdriver.StreamConfig{Enabled: st.StreamEnabled, ViewType: st.StreamViewType}
	}

	full, err := tableAPI(h.db).UpdateTable(r.Context(), req.TableName, update)
	if err != nil {
		writeErr(w, err)
		return
	}

	wire.WriteJSON(w, map[string]any{"TableDescription": h.describeTableShape(full)})
}

func indexUpdates(updates []gsiUpdateJSON) []dbdriver.IndexUpdate {
	out := make([]dbdriver.IndexUpdate, 0, len(updates))

	for i := range updates {
		var update dbdriver.IndexUpdate

		switch u := &updates[i]; {
		case u.Create != nil:
			index := u.Create.config()
			update.Create, update.Throughput = &index, u.Create.throughput()
		case u.Delete != nil:
			update.Delete = u.Delete.IndexName
		}

		out = append(out, update)
	}

	return out
}

// attrDefJSON is one AttributeDefinitions entry on an UpdateTable request.
type attrDefJSON struct {
	AttributeName string `json:"AttributeName"`
	AttributeType string `json:"AttributeType"`
}

// gsiUpdateJSON is one GlobalSecondaryIndexUpdates entry: a GSI Create or Delete.
type gsiUpdateJSON struct {
	Create *secondaryIndexJSON `json:"Create,omitempty"`
	Delete *struct {
		IndexName string `json:"IndexName"`
	} `json:"Delete,omitempty"`
}

// updateContinuousBackups handles UpdateContinuousBackups, toggling point-in-
// time recovery. Without it PITR can never be enabled and
// DescribeContinuousBackups always reports DISABLED.
func (h *Handler) updateContinuousBackups(w http.ResponseWriter, r *http.Request) {
	var req struct {
		TableName                        string `json:"TableName"`
		PointInTimeRecoverySpecification struct {
			PointInTimeRecoveryEnabled bool `json:"PointInTimeRecoveryEnabled"`
		} `json:"PointInTimeRecoverySpecification"`
	}

	if !wire.DecodeJSON(w, r, &req) {
		return
	}

	if _, err := h.db.DescribeTable(r.Context(), req.TableName); err != nil {
		writeErr(w, err)
		return
	}

	enabled := req.PointInTimeRecoverySpecification.PointInTimeRecoveryEnabled

	if ctrl, ok := h.db.(pitrController); ok {
		if err := ctrl.SetPITR(r.Context(), req.TableName, enabled); err != nil {
			writeErr(w, err)
			return
		}
	}

	wire.WriteJSON(w, map[string]any{
		"ContinuousBackupsDescription": map[string]any{
			"ContinuousBackupsStatus":        statusEnabled,
			"PointInTimeRecoveryDescription": h.pitrRecoveryDescription(r.Context(), req.TableName, enabled),
		},
	})
}

// pitrEnabled reports whether point-in-time recovery is on for a table, via the
// optional pitrController capability. A provider without it reports disabled.
func (h *Handler) pitrEnabled(ctx context.Context, table string) bool {
	ctrl, ok := h.db.(pitrController)
	if !ok {
		return false
	}

	on, err := ctrl.GetPITR(ctx, table)

	return err == nil && on
}

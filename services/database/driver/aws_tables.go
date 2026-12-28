package driver

import "context"

// Throughput is a provisioned capacity in units.
type Throughput struct {
	Read, Write int64
}

// TableRequest is a DynamoDB CreateTable request: the table, and what the API
// checks but a table does not keep.
type TableRequest struct {
	Table TableConfig
	// KeyAttributes are the attributes the key schemas of the table and its
	// indexes name, in request order.
	KeyAttributes []string
	// IndexThroughput is the capacity of each entry of Table.GSIs.
	IndexThroughput []Throughput
}

// IndexUpdate creates or deletes one global secondary index. Neither does
// nothing.
type IndexUpdate struct {
	Create     *GSIConfig
	Throughput Throughput
	Delete     string
}

// TableUpdate is a DynamoDB UpdateTable request. A nil or empty field leaves
// the setting as it is.
type TableUpdate struct {
	BillingMode        string
	Throughput         *Throughput
	Indexes            []IndexUpdate
	Attributes         []AttributeDef
	Stream             *StreamConfig
	TableClass         string
	DeletionProtection *bool
}

// TableRequester is an OPTIONAL capability, discovered by type assertion: the
// checks and the update of the DynamoDB table API. The portable CreateTable
// takes tables without attribute definitions or capacity.
type TableRequester interface {
	// ValidateTable checks a CreateTable request.
	ValidateTable(ctx context.Context, req *TableRequest) error
	// UpdateTable applies the whole update or nothing.
	UpdateTable(ctx context.Context, table string, update *TableUpdate) (*TableConfig, error)
	// FindStream returns the table whose enabled stream has the ARN.
	FindStream(ctx context.Context, streamArn string) (*TableConfig, error)
}

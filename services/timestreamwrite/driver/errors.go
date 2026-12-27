package driver

// Amazon Timestream Write exception names, as they appear in the __type member
// of a JSON 1.0 error body. These are the exact names the
// aws-sdk-go-v2/service/timestreamwrite client (and terraform-provider-aws)
// match on.
const (
	ExValidation           = "ValidationException"
	ExResourceNotFound     = "ResourceNotFoundException"
	ExConflict             = "ConflictException"
	ExThrottling           = "ThrottlingException"
	ExServiceQuotaExceeded = "ServiceQuotaExceededException"
	ExInternalServer       = "InternalServerException"
	ExRejectedRecords      = "RejectedRecordsException"
)

// RejectedRecord is one record WriteRecords refused. ExistingVersion is set
// when the rejection is a version conflict.
type RejectedRecord struct {
	RecordIndex     int32
	Reason          string
	ExistingVersion *int64
}

// RejectedRecords are the details of a RejectedRecordsException: the records
// WriteRecords refused. The other records of the request are stored.
type RejectedRecords struct {
	Records []RejectedRecord
}

package driver

// Grafana exception names. These select the precise X-Amzn-Errortype at the
// wire layer for exceptions that do not map one-to-one to canonical cloudemu
// codes.
const (
	ExResourceNotFound = "ResourceNotFoundException"
	ExValidation       = "ValidationException"
	ExConflict         = "ConflictException"
	ExAccessDenied     = "AccessDeniedException"
	ExInternalServer   = "InternalServerException"
	ExQuotaExceeded    = "ServiceQuotaExceededException"
)

// ErrorDetails is what an exception of Managed Grafana carries besides its message.
type ErrorDetails struct {
	ResourceID   string
	ResourceType string
	// Field is the request member that failed validation.
	Field string
}

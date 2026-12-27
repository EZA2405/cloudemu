package driver

// CodeArtifact exception names. These select the precise X-Amzn-Errortype at the
// wire layer.
const (
	ExNotFound     = "ResourceNotFoundException"
	ExValidation   = "ValidationException"
	ExConflict     = "ConflictException"
	ExServiceQuota = "ServiceQuotaExceededException"
	ExInternal     = "InternalServerException"
)

// Resource types a ResourceNotFound, Conflict or ServiceQuotaExceeded error names
// (the ResourceType enum of the CodeArtifact API).
const (
	ResourceTypeDomain         = "domain"
	ResourceTypeRepository     = "repository"
	ResourceTypePackage        = "package"
	ResourceTypePackageVersion = "package-version"
	ResourceTypeAsset          = "asset"
)

// ReasonFieldValidationFailed is the ValidationException reason reported for a
// request field that fails the API's constraints.
const ReasonFieldValidationFailed = "FIELD_VALIDATION_FAILED"

// ErrorDetails is what an exception of CodeArtifact carries besides its message.
type ErrorDetails struct {
	ResourceID   string
	ResourceType string
	// Reason is the reason member of a ValidationException.
	Reason string
}

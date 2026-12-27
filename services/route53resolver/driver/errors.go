package driver

// Route 53 Resolver exception names that have no canonical error code of their
// own. A TypedError carries one so the wire layer can surface the exact AWS
// exception while the error still answers to its canonical code.
const (
	ExceptionResourceInUse = "ResourceInUseException"
	ExceptionConflict      = "ConflictException"
	ExceptionValidation    = "ValidationException"
)

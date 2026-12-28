package cloudwatchlogs

import "github.com/stackshy/cloudemu/v2/errors"

// The largest page of each list operation.
const (
	maxListLogGroupsLimit         = 1000
	maxDescribeMetricFiltersLimit = 50
	maxDescribeQueries            = 1000
	maxDescribeExportTasks        = 50
)

// checkPageSize refuses a page size outside 1 to limit. 0 is the default size.
func checkPageSize(member string, size, limit int) error {
	if size >= 0 && size <= limit {
		return nil
	}

	return errors.Newf(errors.InvalidArgument, "1 validation error detected: Value at '%s' failed to satisfy constraint: "+
		"Member must have value between 1 and %d", member, limit)
}

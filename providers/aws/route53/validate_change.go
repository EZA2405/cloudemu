package route53

import (
	"strings"

	"github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/dns/driver"
)

// recordTypes is the RRType enum real Route 53 accepts.
//
//nolint:gochecknoglobals // read-only lookup table.
var recordTypes = map[string]bool{
	"SOA": true, "A": true, "TXT": true, typeNS: true, typeCNAME: true, "MX": true,
	"NAPTR": true, "PTR": true, "SRV": true, "SPF": true, "AAAA": true, "CAA": true,
	"DS": true, "TLSA": true, "SSHFP": true, "SVCB": true, "HTTPS": true,
}

// exactlyOneOfMsg is the InvalidInput text real Route 53 returns when a record
// set has both or neither of an alias and a TTL with values.
const exactlyOneOfMsg = "Invalid request: Expected exactly one of [AliasTarget, all of [TTL, and ResourceRecords], " +
	"or TrafficPolicyInstanceId], but found %s in Change with [Name=%s, Type=%s]"

// validateChanges checks every change on its own, before the batch is compared
// with the zone's record sets.
func validateChanges(zoneName string, changes []driver.RecordChange) error {
	for i := range changes {
		if err := validateChange(zoneName, &changes[i]); err != nil {
			return err
		}
	}

	return nil
}

// validateRecordPlace checks a record set against the zone's name and its
// routing policy.
func validateRecordPlace(zoneName string, rr *driver.RecordConfig) error {
	// The apex holds the SOA and NS record sets, so it can only use an address or
	// an alias.
	if strings.EqualFold(rr.Type, typeCNAME) && sameDNSName(rr.Name, zoneName) {
		return errors.Newf(errors.FailedPrecondition,
			"RRSet of type CNAME with DNS name %s is not permitted at apex in zone %s", fqdn(rr.Name), fqdn(zoneName))
	}

	// The set identifier tells weighted record sets of one name and type apart.
	if rr.Weight != nil && rr.SetID == "" {
		return errors.Newf(errors.FailedPrecondition,
			"record set %q %s: SetIdentifier is required for weighted routing", rr.Name, rr.Type)
	}

	return nil
}

func validateChange(zoneName string, ch *driver.RecordChange) error {
	rr := &ch.Record

	if rr.Name == "" || rr.Type == "" {
		return errors.New(errors.InvalidArgument, "record set name and type are required")
	}

	if err := validateRecordType(rr.Type); err != nil {
		return err
	}

	if err := validateRecordShape(ch); err != nil {
		return err
	}

	if err := validateRecordPlace(zoneName, rr); err != nil {
		return err
	}

	if err := validateRecordValues(rr); err != nil {
		return err
	}

	switch ch.Action {
	case driver.RecordCreate, driver.RecordDelete, driver.RecordUpsert:
		return nil
	default:
		return errors.Newf(errors.InvalidArgument, "unsupported change action %q", ch.Action)
	}
}

// validateRecordType rejects a type outside the RRType enum. Case is ignored,
// the same way record sets are matched.
func validateRecordType(rtype string) error {
	if recordTypes[strings.ToUpper(rtype)] {
		return nil
	}

	return errors.Newf(errors.InvalidArgument,
		"1 validation error detected: Value '%s' at 'resourceRecordSet.type' failed to satisfy constraint: "+
			"Member must satisfy enum value set: [SOA, A, TXT, NS, CNAME, MX, NAPTR, PTR, SRV, SPF, AAAA, CAA, DS, "+
			"TLSA, SSHFP, SVCB, HTTPS]", rtype)
}

// validateRecordShape checks that a record set is either an alias or a plain
// record with a TTL and at least one value.
func validateRecordShape(ch *driver.RecordChange) error {
	rr := &ch.Record
	hasTTL := ch.TTLSet || rr.TTL != 0

	if rr.AliasTarget != nil && (hasTTL || len(rr.Values) > 0) {
		return errors.Newf(errors.InvalidArgument, exactlyOneOfMsg, "more than one", rr.Name, rr.Type)
	}

	if rr.AliasTarget == nil && (!hasTTL || len(rr.Values) == 0) {
		return errors.Newf(errors.InvalidArgument, exactlyOneOfMsg, "none", rr.Name, rr.Type)
	}

	return nil
}

// validateRecordValues checks the values of a plain record against its type.
func validateRecordValues(rr *driver.RecordConfig) error {
	if rr.AliasTarget != nil {
		return nil
	}

	if strings.EqualFold(rr.Type, typeCNAME) && len(rr.Values) != 1 {
		return errors.Newf(errors.FailedPrecondition,
			"RRSet of type CNAME with DNS name %s must have exactly one value", fqdn(rr.Name))
	}

	return validateAddresses(rr)
}

// validateAddresses words a bad A or AAAA value the way Route 53 does.
func validateAddresses(rr *driver.RecordConfig) error {
	bad, ok := errors.DetailOf[driver.InvalidRecordValue](driver.ValidateAddresses(rr.Type, rr.Values))
	if !ok {
		return nil
	}

	if strings.EqualFold(rr.Type, "A") {
		return errors.Newf(errors.FailedPrecondition,
			"[Invalid Resource Record: 'FATAL problem: ARRDATAIllegalIPv4Address "+
				"(Value is not a valid IPv4 address) encountered with '%s'']", bad.Value)
	}

	return errors.Newf(errors.FailedPrecondition,
		"[Invalid Resource Record: 'FATAL problem: AAAARRDATAIllegalIPv6Address "+
			"(Value is not a valid IPv6 address) encountered with '%s'']", bad.Value)
}

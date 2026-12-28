package vcn

import (
	"context"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/networking/driver"
)

// AddNSGRules implements driver.OCINetwork.
func (m *Mock) AddNSGRules(ctx context.Context, nsgID string, rules []driver.OCINSGRule) ([]driver.OCINSGRule, error) {
	if err := checkRules(rules); err != nil {
		return nil, err
	}

	added := make([]driver.OCINSGRule, 0, len(rules))

	for i := range rules {
		rule, err := m.addNSGRule(ctx, nsgID, &rules[i])
		if err != nil {
			return nil, err
		}

		added = append(added, rule)
	}

	return added, nil
}

// RemoveNSGRules implements driver.OCINetwork.
func (m *Mock) RemoveNSGRules(ctx context.Context, nsgID string, ruleIDs []string) error {
	for _, id := range ruleIDs {
		if err := m.removeNSGRule(ctx, nsgID, id); err != nil {
			return err
		}
	}

	return nil
}

// UpdateNSGRules implements driver.OCINetwork. Every rule is checked before
// one is removed, so a refused update keeps the rules.
func (m *Mock) UpdateNSGRules(ctx context.Context, nsgID string, rules []driver.OCINSGRule) ([]driver.OCINSGRule, error) {
	if err := checkRules(rules); err != nil {
		return nil, err
	}

	info, err := m.GetNSG(ctx, nsgID)
	if err != nil {
		return nil, err
	}

	for i := range rules {
		if _, ok := findRule(info, rules[i].ID); !ok {
			return nil, cerrors.Newf(cerrors.NotFound, "security rule %q not found", rules[i].ID)
		}
	}

	updated := make([]driver.OCINSGRule, 0, len(rules))

	for i := range rules {
		if err := m.removeNSGRule(ctx, nsgID, rules[i].ID); err != nil {
			return nil, err
		}

		rule, err := m.addNSGRule(ctx, nsgID, &rules[i])
		if err != nil {
			return nil, err
		}

		updated = append(updated, rule)
	}

	return updated, nil
}

func checkRules(rules []driver.OCINSGRule) error {
	for i := range rules {
		if err := driver.ValidateSecurityRule(&rules[i].Rule); err != nil {
			return err
		}
	}

	return nil
}

func (m *Mock) addNSGRule(ctx context.Context, nsgID string, r *driver.OCINSGRule) (driver.OCINSGRule, error) {
	add, direction := m.AddIngressRule, driver.OCIDirectionIngress
	if r.Egress {
		add, direction = m.AddEgressRule, driver.OCIDirectionEgress
	}

	rule := r.Rule
	rule.CIDR = orAnywhere(rule.CIDR)

	return driver.OCINSGRule{ID: driver.OCIRuleID(direction, &rule), Egress: r.Egress, Rule: rule}, add(ctx, nsgID, rule)
}

func (m *Mock) removeNSGRule(ctx context.Context, nsgID, ruleID string) error {
	info, err := m.GetNSG(ctx, nsgID)
	if err != nil {
		return err
	}

	r, ok := findRule(info, ruleID)

	switch {
	case !ok:
		return cerrors.Newf(cerrors.NotFound, "security rule %s not found in %s", ruleID, nsgID)
	case r.Egress:
		return m.RemoveEgressRule(ctx, nsgID, r.Rule)
	default:
		return m.RemoveIngressRule(ctx, nsgID, r.Rule)
	}
}

// findRule returns the rule of an NSG with the given id, ingress first.
func findRule(info *driver.SecurityGroupInfo, id string) (driver.OCINSGRule, bool) {
	for i := range info.IngressRules {
		if driver.OCIRuleID(driver.OCIDirectionIngress, &info.IngressRules[i]) == id {
			return driver.OCINSGRule{ID: id, Rule: info.IngressRules[i]}, true
		}
	}

	for i := range info.EgressRules {
		if driver.OCIRuleID(driver.OCIDirectionEgress, &info.EgressRules[i]) == id {
			return driver.OCINSGRule{ID: id, Egress: true, Rule: info.EgressRules[i]}, true
		}
	}

	return driver.OCINSGRule{}, false
}

package httpapi_test

import (
	"slices"
	"testing"

	"lookly/internal/admin"
	"lookly/internal/contracttest"
)

// The audit log's Amal filter takes admin.AuditActions(), and every answer
// carries an action of the contract's AdminAuditAction: the two lists are
// one, in the same order, so an action added to one is added to the other.
func TestTheAuditActionsAreTheContracts(t *testing.T) {
	t.Parallel()
	schema := contracttest.Document(t).Components.Schemas["AdminAuditAction"]
	if schema == nil || schema.Value == nil {
		t.Fatal("the contract has no AdminAuditAction")
	}
	var contract []string
	for _, v := range schema.Value.Enum {
		contract = append(contract, v.(string))
	}
	if got := admin.AuditActions(); !slices.Equal(got, contract) {
		t.Errorf("admin.AuditActions() = %v\nthe contract's AdminAuditAction = %v", got, contract)
	}
}

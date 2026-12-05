package httpapi_test

import (
	"slices"
	"testing"

	"lookly/internal/contracttest"
	"lookly/internal/jobs"
)

// The system status lists the worker's scheduled jobs, and the contract
// names each kind it may carry: the two lists are one.
func TestTheStatusJobsAreTheContracts(t *testing.T) {
	t.Parallel()
	schema := contracttest.Document(t).Components.Schemas["AdminStatusJob"]
	if schema == nil || schema.Value == nil || schema.Value.Properties["kind"] == nil {
		t.Fatal("the contract has no AdminStatusJob.kind")
	}
	var contract []string
	for _, v := range schema.Value.Properties["kind"].Value.Enum {
		contract = append(contract, v.(string))
	}
	var scheduled []string
	for _, j := range jobs.Scheduled() {
		scheduled = append(scheduled, j.Kind)
	}
	if !slices.Equal(scheduled, contract) {
		t.Errorf("jobs.Scheduled() kinds = %v\nthe contract's AdminStatusJob.kind = %v", scheduled, contract)
	}
}

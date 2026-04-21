package runner

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os/exec"
)

// PolicyViolation represents a single policy check failure.
type PolicyViolation struct {
	Rule     string `json:"rule"`
	Severity string `json:"severity"`
	Message  string `json:"message"`
	File     string `json:"file"`
}

type opaResult struct {
	Result []struct {
		Expressions []struct {
			Value json.RawMessage `json:"value"`
		} `json:"expressions"`
	} `json:"result"`
}

// OPA policy packages to evaluate.
var opaPolicies = []struct {
	query    string
	ruleName string
}{
	{"data.platform.tagging.deny", "tagging"},
	{"data.platform.security.deny", "security"},
	{"data.platform.compute.deny", "compute"},
	{"data.platform.networking.deny", "networking"},
}

// OPAEval runs all OPA policy packages against the given input file.
func OPAEval(ctx context.Context, inputPath, policyPath string) ([]PolicyViolation, error) {
	var all []PolicyViolation
	for _, p := range opaPolicies {
		violations, err := opaEvalQuery(ctx, inputPath, policyPath, p.query, p.ruleName)
		if err != nil {
			return nil, fmt.Errorf("evaluating %s: %w", p.ruleName, err)
		}
		all = append(all, violations...)
	}
	return all, nil
}

// OPAEvalPlanJSON evaluates OPA policies against a Terraform plan JSON file.
// Returns violations and whether the plan should be blocked.
func OPAEvalPlanJSON(ctx context.Context, planJSONPath, policyPath string) ([]PolicyViolation, error) {
	return OPAEval(ctx, planJSONPath, policyPath)
}

func opaEvalQuery(ctx context.Context, inputPath, policyPath, query, ruleName string) ([]PolicyViolation, error) {
	cmd := exec.CommandContext(ctx, "opa", "eval",
		"--data", policyPath,
		"--input", inputPath,
		"--format", "json",
		query,
	)

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return nil, fmt.Errorf("opa eval %s: %w\n%s", query, err, stderr.String())
	}

	var result opaResult
	if err := json.Unmarshal(stdout.Bytes(), &result); err != nil {
		return nil, fmt.Errorf("parsing opa output: %w", err)
	}

	var violations []PolicyViolation
	for _, r := range result.Result {
		for _, expr := range r.Expressions {
			var msgs []string
			if err := json.Unmarshal(expr.Value, &msgs); err != nil {
				continue
			}
			for _, msg := range msgs {
				violations = append(violations, PolicyViolation{
					Rule:     ruleName,
					Severity: "HIGH",
					Message:  msg,
					File:     inputPath,
				})
			}
		}
	}
	return violations, nil
}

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

// OPAEval runs opa eval against the target path using the given policy path.
func OPAEval(ctx context.Context, targetPath, policyPath string) ([]PolicyViolation, error) {
	cmd := exec.CommandContext(ctx, "opa", "eval",
		"--data", policyPath,
		"--input", targetPath,
		"--format", "json",
		"data.platform.deny",
	)

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return nil, fmt.Errorf("opa eval: %w\n%s", err, stderr.String())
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
					Rule:     "opa-deny",
					Severity: "HIGH",
					Message:  msg,
					File:     targetPath,
				})
			}
		}
	}
	return violations, nil
}

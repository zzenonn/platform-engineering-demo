package runner

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os/exec"
)

type tfsecOutput struct {
	Results []struct {
		RuleID      string `json:"rule_id"`
		Description string `json:"description"`
		Severity    string `json:"severity"`
		Location    struct {
			Filename string `json:"filename"`
		} `json:"location"`
	} `json:"results"`
}

// TFSecScan runs tfsec against the target path with an optional custom rules directory.
func TFSecScan(ctx context.Context, targetPath, rulesPath string) ([]PolicyViolation, error) {
	args := []string{targetPath, "--format", "json"}
	if rulesPath != "" {
		args = append(args, "--custom-check-dir", rulesPath)
	}

	cmd := exec.CommandContext(ctx, "tfsec", args...)

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	// tfsec exits non-zero when it finds issues.
	_ = cmd.Run()

	if stdout.Len() == 0 {
		return nil, fmt.Errorf("tfsec produced no output: %s", stderr.String())
	}

	var result tfsecOutput
	if err := json.Unmarshal(stdout.Bytes(), &result); err != nil {
		return nil, fmt.Errorf("parsing tfsec output: %w", err)
	}

	var violations []PolicyViolation
	for _, r := range result.Results {
		violations = append(violations, PolicyViolation{
			Rule:     r.RuleID,
			Severity: r.Severity,
			Message:  r.Description,
			File:     r.Location.Filename,
		})
	}
	return violations, nil
}
